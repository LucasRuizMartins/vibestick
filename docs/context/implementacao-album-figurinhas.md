# Plano de Implementação Detalhado — Álbum de Figurinhas Copa do Mundo

> Derivado do documento de arquitetura. Cada semana contém tarefas atômicas, ordem de execução, critérios de aceite e pontos de atenção técnica.

---

## Sumário

1. [Semana 1 — Fundação e Autenticação](#semana-1--fundação-e-autenticação)
2. [Semana 2 — Core do Álbum: Visualização](#semana-2--core-do-álbum-visualização)
3. [Semana 3 — Interação: Marcar e Contar](#semana-3--interação-marcar-e-contar)
4. [Semana 4 — Compartilhamento Público](#semana-4--compartilhamento-público)
5. [Semana 5 — Polimento e UX](#semana-5--polimento-e-ux)
6. [Semana 6 — Deploy, Testes e Launch](#semana-6--deploy-testes-e-launch)

---

## Semana 1 — Fundação e Autenticação

**Meta:** infraestrutura base funcionando. Ao final, um usuário consegue se cadastrar, logar e persistir sessão.

---

### [x] Dia 1 — Setup do projeto 

**Tarefas:**

1. Criar projeto Next.js 14 com App Router e TypeScript:
   ```bash
   npx create-next-app@latest album-figurinhas \
     --typescript --tailwind --eslint --app --src-dir
   ```
2. Instalar dependências iniciais:
   ```bash
   npm install @supabase/supabase-js @supabase/ssr zustand
   npm install -D @types/node
   ```
3. Criar projeto no Supabase (dashboard) e salvar `SUPABASE_URL` e `SUPABASE_ANON_KEY`.
4. Configurar variáveis de ambiente:
   ```
   # .env.local
   NEXT_PUBLIC_SUPABASE_URL=...
   NEXT_PUBLIC_SUPABASE_ANON_KEY=...
   ```
5. Criar cliente Supabase para server e client components:
   - `src/lib/supabase/server.ts` — usando `createServerClient` do `@supabase/ssr`
   - `src/lib/supabase/client.ts` — usando `createBrowserClient`
6. Configurar middleware Next.js para refresh automático de sessão (`src/middleware.ts`).

**Critério de aceite:** `npm run dev` sobe sem erros; cliente Supabase instanciado corretamente nos dois contextos.

---

### [x] Dia 2 — Schema do banco de dados

**Tarefas:**

1. No Supabase SQL Editor, criar as tabelas na seguinte ordem (respeitando FKs):

   ```sql
   -- 1. selections
   CREATE TABLE selections (
     id          SERIAL PRIMARY KEY,
     name        TEXT NOT NULL,
     flag_emoji  TEXT NOT NULL,
     sort_order  INT  NOT NULL
   );

   -- 2. stickers
   CREATE TABLE stickers (
     id            SERIAL PRIMARY KEY,
     selection_id  INT  NOT NULL REFERENCES selections(id),
     code          TEXT NOT NULL UNIQUE,
     player_name   TEXT NOT NULL,
     position      TEXT NOT NULL,
     album_page    INT  NOT NULL,
     album_position INT NOT NULL
   );

   -- 3. users (extende auth.users do Supabase)
   CREATE TABLE users (
     id           UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
     email        TEXT NOT NULL UNIQUE,
     username     TEXT NOT NULL UNIQUE,
     display_name TEXT NOT NULL,
     avatar_url   TEXT,
     public_slug  TEXT NOT NULL UNIQUE,
     created_at   TIMESTAMPTZ DEFAULT now()
   );

   -- 4. user_stickers
   CREATE TABLE user_stickers (
     id                 UUID DEFAULT gen_random_uuid() PRIMARY KEY,
     user_id            UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
     sticker_id         INT  NOT NULL REFERENCES stickers(id),
     owned              BOOL NOT NULL DEFAULT false,
     quantity_owned     INT  NOT NULL DEFAULT 0,
     quantity_for_trade INT  NOT NULL DEFAULT 0,
     updated_at         TIMESTAMPTZ DEFAULT now(),
     UNIQUE (user_id, sticker_id)
   );
   ```

2. Criar índices de performance:
   ```sql
   CREATE INDEX idx_user_stickers_user_id    ON user_stickers(user_id);
   CREATE INDEX idx_user_stickers_sticker_id ON user_stickers(sticker_id);
   CREATE INDEX idx_stickers_selection_id    ON stickers(selection_id);
   CREATE INDEX idx_users_public_slug        ON users(public_slug);
   ```

3. Criar trigger para atualizar `updated_at` automaticamente:
   ```sql
   CREATE OR REPLACE FUNCTION update_updated_at()
   RETURNS TRIGGER AS $$
   BEGIN NEW.updated_at = now(); RETURN NEW; END;
   $$ LANGUAGE plpgsql;

   CREATE TRIGGER trg_user_stickers_updated_at
     BEFORE UPDATE ON user_stickers
     FOR EACH ROW EXECUTE FUNCTION update_updated_at();
   ```

**Critério de aceite:** todas as tabelas criadas; consulta `SELECT * FROM stickers LIMIT 1` retorna sem erro (tabela vazia ainda).

---

### Dia 3 — Seed das figurinhas

**Tarefas:**

1. Preparar CSV com as ~700 figurinhas. Colunas mínimas:
   `selection_name, flag_emoji, sort_order, code, player_name, position, album_page, album_position`

2. **Validação manual antes do import:** mapear manualmente uma seleção completa (ex: Brasil) e conferir `album_page` e `album_position` contra o álbum físico. Corrigir o CSV antes de prosseguir. Esse passo é crítico — retrabalho posterior é custoso.

3. Converter CSV para SQL usando script Python:
   ```python
   import csv, sys
   rows = list(csv.DictReader(open("stickers.csv")))
   # Inserir selections únicas primeiro, depois stickers
   ```

4. Executar o SQL gerado no Supabase. Verificar contagem:
   ```sql
   SELECT COUNT(*) FROM stickers;           -- ~700
   SELECT COUNT(*) FROM selections;         -- ~32 seleções
   SELECT * FROM stickers WHERE code = 'BRA-1'; -- conferir um registro manual
   ```

**Critério de aceite:** seed completo sem erros; contagem bate com o álbum físico; seleção Brasil validada manualmente página a página.

---

### Dia 4 — Autenticação

**Tarefas:**

1. Habilitar no Supabase: Email/senha + Google OAuth (configurar Client ID e Secret do Google Cloud Console).

2. Criar função de geração de `public_slug` a partir do `username`:
   ```typescript
   // src/lib/slug.ts
   export function generateSlug(username: string): string {
     return username
       .toLowerCase()
       .normalize("NFD")
       .replace(/[\u0300-\u036f]/g, "") // remove acentos
       .replace(/[^a-z0-9-]/g, "-")
       .replace(/-+/g, "-")
       .replace(/^-|-$/g, "");
   }
   ```

3. Criar Database Function no Supabase para criar o registro em `users` após signup (via trigger em `auth.users`):
   ```sql
   CREATE OR REPLACE FUNCTION handle_new_user()
   RETURNS TRIGGER AS $$
   BEGIN
     INSERT INTO users (id, email, username, display_name, public_slug)
     VALUES (
       NEW.id,
       NEW.email,
       split_part(NEW.email, '@', 1),           -- username provisório
       COALESCE(NEW.raw_user_meta_data->>'name', split_part(NEW.email, '@', 1)),
       split_part(NEW.email, '@', 1)             -- slug provisório
     );
     RETURN NEW;
   END;
   $$ LANGUAGE plpgsql SECURITY DEFINER;

   CREATE TRIGGER on_auth_user_created
     AFTER INSERT ON auth.users
     FOR EACH ROW EXECUTE FUNCTION handle_new_user();
   ```
   > **Atenção:** slug provisório pode colidir — tratar no fluxo de onboarding (Semana 5).

4. Criar páginas de autenticação:
   - `src/app/(auth)/login/page.tsx` — formulário email/senha + botão Google
   - `src/app/(auth)/register/page.tsx` — formulário com campo `username`
   - `src/app/(auth)/layout.tsx` — layout centralizado simples

5. Criar API route de callback OAuth:
   - `src/app/auth/callback/route.ts` — troca `code` por sessão via `supabase.auth.exchangeCodeForSession()`

**Critério de aceite:** cadastro com email funciona; login com email funciona; login com Google funciona; sessão persiste ao recarregar a página.

---

### Dia 5 — Row-Level Security

**Tarefas:**

1. Habilitar RLS em todas as tabelas:
   ```sql
   ALTER TABLE users          ENABLE ROW LEVEL SECURITY;
   ALTER TABLE user_stickers  ENABLE ROW LEVEL SECURITY;
   ALTER TABLE stickers       ENABLE ROW LEVEL SECURITY;
   ALTER TABLE selections     ENABLE ROW LEVEL SECURITY;
   ```

2. Criar políticas:
   ```sql
   -- stickers e selections são públicos (leitura)
   CREATE POLICY "public_read_stickers"    ON stickers    FOR SELECT USING (true);
   CREATE POLICY "public_read_selections"  ON selections  FOR SELECT USING (true);

   -- users: cada um vê e edita apenas o próprio perfil
   CREATE POLICY "owner_read_user"   ON users FOR SELECT USING (auth.uid() = id);
   CREATE POLICY "owner_update_user" ON users FOR UPDATE USING (auth.uid() = id);

   -- user_stickers: dono escreve; qualquer um lê via slug
   CREATE POLICY "owner_write" ON user_stickers
     FOR ALL USING (auth.uid() = user_id);

   CREATE POLICY "public_read" ON user_stickers
     FOR SELECT USING (
       EXISTS (
         SELECT 1 FROM users
         WHERE users.id = user_stickers.user_id
       )
     );
   ```
   > **Nota:** a política `public_read` será refinada na Semana 4 para filtrar por slug. Por ora, permite leitura pública para não bloquear o desenvolvimento.

3. Testar RLS no Supabase Table Editor: confirmar que usuário não autenticado não consegue inserir em `user_stickers`.

**Critério de aceite:** usuário autenticado consegue ler/escrever seus próprios dados; usuário não autenticado é bloqueado em escritas.

---

### Entregável da Semana 1

Usuário consegue acessar `/register`, criar conta, logar e ver uma página de dashboard em branco. Sessão persiste ao fechar e reabrir o navegador. Banco populado com as ~700 figurinhas.

---

## Semana 2 — Core do Álbum: Visualização

**Meta:** usuário autenticado vê o álbum completo organizado por seleções.

---

### Dia 1 — API Routes de leitura

**Tarefas:**

1. Criar `src/app/api/stickers/route.ts`:
   ```typescript
   // GET /api/stickers?selection_id=1
   // Retorna todas as figurinhas de uma seleção
   ```
   - Validar `selection_id` (número inteiro, obrigatório)
   - Query: `SELECT * FROM stickers WHERE selection_id = $1 ORDER BY album_page, album_position`
   - Retorno: `{ stickers: Sticker[] }`

2. Criar `src/app/api/my-collection/route.ts`:
   ```typescript
   // GET /api/my-collection
   // Retorna user_stickers do usuário autenticado
   ```
   - Requer sessão válida (retornar 401 caso contrário)
   - Query: `SELECT * FROM user_stickers WHERE user_id = $1`
   - Retorno: `{ collection: UserSticker[] }` — mapa indexado por `sticker_id` é mais eficiente

3. Criar `src/app/api/selections/route.ts`:
   ```typescript
   // GET /api/selections
   // Retorna todas as seleções ordenadas por sort_order
   ```

4. Definir tipos TypeScript compartilhados em `src/types/index.ts`:
   ```typescript
   export interface Sticker { id: number; selection_id: number; code: string; player_name: string; position: string; album_page: number; album_position: number; }
   export interface UserSticker { id: string; user_id: string; sticker_id: number; owned: boolean; quantity_owned: number; quantity_for_trade: number; }
   export interface Selection { id: number; name: string; flag_emoji: string; sort_order: number; }
   ```

**Critério de aceite:** chamadas via `curl` ou Postman retornam dados corretos; rota `my-collection` retorna 401 sem token.

---

### Dia 2 — Zustand Store

**Tarefas:**

1. Criar `src/stores/collection.ts`:
   ```typescript
   import { create } from 'zustand';
   import type { UserSticker } from '@/types';

   interface CollectionStore {
     stickers: Record<number, UserSticker>;
     isLoading: boolean;
     loadCollection: () => Promise<void>;
     toggleOwned: (stickerId: number) => void;
     setQuantity: (stickerId: number, qty: number) => void;
     setForTrade: (stickerId: number, qty: number) => void;
     syncWithServer: (stickerId: number) => Promise<void>;
   }

   export const useCollectionStore = create<CollectionStore>((set, get) => ({
     stickers: {},
     isLoading: false,

     loadCollection: async () => {
       set({ isLoading: true });
       const res = await fetch('/api/my-collection');
       const { collection } = await res.json();
       const map = Object.fromEntries(collection.map((s: UserSticker) => [s.sticker_id, s]));
       set({ stickers: map, isLoading: false });
     },

     toggleOwned: (stickerId) => {
       // Optimistic update — sincronização em background via syncWithServer
       set(state => {
         const current = state.stickers[stickerId];
         return {
           stickers: {
             ...state.stickers,
             [stickerId]: { ...current, owned: !current?.owned }
           }
         };
       });
       get().syncWithServer(stickerId);
     },

     setQuantity: (stickerId, qty) => {
       set(state => ({
         stickers: {
           ...state.stickers,
           [stickerId]: { ...state.stickers[stickerId], quantity_owned: qty }
         }
       }));
       get().syncWithServer(stickerId);
     },

     setForTrade: (stickerId, qty) => {
       set(state => ({
         stickers: {
           ...state.stickers,
           [stickerId]: { ...state.stickers[stickerId], quantity_for_trade: qty }
         }
       }));
       get().syncWithServer(stickerId);
     },

     syncWithServer: async (stickerId) => {
       const sticker = get().stickers[stickerId];
       await fetch(`/api/my-collection/${stickerId}`, {
         method: 'PATCH',
         headers: { 'Content-Type': 'application/json' },
         body: JSON.stringify(sticker)
       });
       // Em caso de erro: reverter estado e exibir toast (implementar Semana 5)
     }
   }));
   ```

**Critério de aceite:** store instancia sem erros; `loadCollection` popula o mapa de stickers.

---

### Dia 3 — Componentes base do álbum

**Tarefas:**

1. **`StickerCard`** (`src/components/album/StickerCard.tsx`):
   - Props: `sticker: Sticker`, `userSticker?: UserSticker`, `onToggle: () => void`
   - Estado visual derivado das props:
     - `missing` — `!userSticker?.owned` → fundo cinza, texto desbotado
     - `owned` — `owned && quantity_owned === 1` → fundo branco, borda verde
     - `repeated` — `owned && quantity_owned > 1` → badge com quantidade
   - Exibir: código (`BRA-1`), nome do jogador (truncado), ícone de posição
   - Click no card chama `onToggle`

2. **`StickerTooltip`** (`src/components/album/StickerTooltip.tsx`):
   - Envolver `StickerCard` com tooltip (usar Radix UI Tooltip ou CSS puro)
   - Exibir ao hover: nome completo, posição, código

3. **`QuantityBadge`** (`src/components/album/QuantityBadge.tsx`):
   - Props: `quantity: number`, `onIncrement: () => void`, `onDecrement: () => void`
   - Visível apenas quando `owned && quantity_owned > 0`
   - Botões `+` e `-`; decrementar abaixo de 0 é bloqueado

**Critério de aceite:** storybook manual — renderizar os 3 estados do `StickerCard` em `/dev` ou em uma página de teste.

---

### Dia 4 — Layout do álbum

**Tarefas:**

1. **`SelectionGrid`** (`src/components/album/SelectionGrid.tsx`):
   - Props: `stickers: Sticker[]`, `userStickers: Record<number, UserSticker>`
   - Agrupa stickers por `album_page`
   - Dentro de cada página, posiciona stickers usando CSS Grid com `album_position` como referência
   - Layout deve ser visualmente fiel ao álbum físico (verificar com álbum em mãos)

2. **`AlbumSpread`** (`src/components/album/AlbumSpread.tsx`):
   - Wrapper visual de uma "página dupla" do álbum
   - Exibe número da página e seleção

3. **`SelectionNav`** (`src/components/album/SelectionNav.tsx`):
   - Props: `selections: Selection[]`, `activeId: number`, `onSelect: (id: number) => void`
   - Tabs horizontais com scroll; cada tab exibe `flag_emoji` + nome da seleção
   - Responsivo: em mobile, tabs viram dropdown ou scroll horizontal

**Critério de aceite:** renderizar seleção Brasil completa com layout correto.

---

### Dia 5 — Página do álbum

**Tarefas:**

1. Criar `src/app/(app)/album/page.tsx`:
   - Rota protegida — redirecionar para `/login` se não autenticado
   - No `useEffect`: carregar `selections` + `loadCollection()` do store
   - Estado local: `activeSelectionId` (primeira seleção por padrão)
   - Ao trocar seleção: fetch de `/api/stickers?selection_id=X`
   - Renderizar: `SelectionNav` + `SelectionGrid`

2. Criar `src/app/(app)/layout.tsx`:
   - Layout autenticado com header (logo + menu + avatar)
   - Verificar sessão server-side; redirecionar se não autenticado

3. Criar `src/app/(app)/dashboard/page.tsx` (placeholder):
   - Apenas texto "Dashboard — em construção" por enquanto

**Critério de aceite:** usuário logado acessa `/album`, vê todas as seleções na nav, clica numa seleção e vê as figurinhas corretas no grid.

---

### Entregável da Semana 2

Usuário vê o álbum completo organizado por seleções. Os cards mostram os estados corretos (missing por padrão, já que nenhuma figurinha foi marcada ainda). Layout visual fiel ao álbum físico.

---

## Semana 3 — Interação: Marcar e Contar

**Meta:** funcionalidade core completa — coleção totalmente gerenciável.

---

### Dia 1 — API Route de mutação

**Tarefas:**

1. Criar `src/app/api/my-collection/[sticker_id]/route.ts`:
   ```typescript
   // PATCH /api/my-collection/[sticker_id]
   // Body: { owned?: boolean, quantity_owned?: number, quantity_for_trade?: number }
   ```
   - Validar que `sticker_id` é número inteiro válido
   - Validar body com Zod:
     ```typescript
     const schema = z.object({
       owned: z.boolean().optional(),
       quantity_owned: z.number().int().min(0).optional(),
       quantity_for_trade: z.number().int().min(0).optional(),
     });
     ```
   - Usar `UPSERT` (INSERT ... ON CONFLICT DO UPDATE):
     ```sql
     INSERT INTO user_stickers (user_id, sticker_id, owned, quantity_owned, quantity_for_trade)
     VALUES ($1, $2, $3, $4, $5)
     ON CONFLICT (user_id, sticker_id)
     DO UPDATE SET
       owned = EXCLUDED.owned,
       quantity_owned = EXCLUDED.quantity_owned,
       quantity_for_trade = EXCLUDED.quantity_for_trade,
       updated_at = now();
     ```
   - Retornar o registro atualizado

2. Instalar Zod para validação:
   ```bash
   npm install zod
   ```

**Critério de aceite:** `PATCH` com body válido retorna 200 e o registro; body inválido retorna 400 com mensagem de erro clara.

---

### Dia 2 — Interatividade no StickerCard

**Tarefas:**

1. Conectar `StickerCard` ao Zustand store:
   ```typescript
   const { stickers, toggleOwned } = useCollectionStore();
   const userSticker = stickers[sticker.id];
   ```
2. Ao clicar no card: `toggleOwned(sticker.id)` — a UI atualiza imediatamente (optimistic).
3. Adicionar tratamento de erro no `syncWithServer`:
   - Se a API retornar erro, reverter o estado no store
   - Exibir toast de erro (usar biblioteca leve como `sonner`)
4. Testar o fluxo completo: click → update visual imediato → sincronização background → verificar no banco.

**Critério de aceite:** marcar figurinha atualiza visualmente sem delay perceptível; dado persiste ao recarregar a página.

---

### Dia 3 — Contador de repetidas

**Tarefas:**

1. Integrar `QuantityBadge` ao `StickerCard`:
   - Visível quando `owned === true`
   - `onIncrement`: `setQuantity(stickerId, quantity_owned + 1)`
   - `onDecrement`: `setQuantity(stickerId, Math.max(1, quantity_owned - 1))` — mínimo 1 se owned
2. Lógica de estado: quando `quantity_owned === 1`, card mostra estado `owned`; quando `> 1`, mostra estado `repeated` com badge.
3. Controles `+/-` para `quantity_for_trade` — exibir apenas quando `quantity_owned > 1`:
   - Máximo de `quantity_for_trade` é `quantity_owned - 1` (sempre fica com pelo menos 1)

**Critério de aceite:** adicionar 3 cópias de uma figurinha; marcar 2 para troca; verificar no banco que `quantity_owned=3, quantity_for_trade=2`.

---

### Dia 4 — ProgressSummary

**Tarefas:**

1. Criar API Route `GET /api/my-collection/progress`:
   ```sql
   SELECT
     s.selection_id,
     sel.name,
     sel.flag_emoji,
     COUNT(*) FILTER (WHERE us.owned = true) AS owned_count,
     COUNT(*) AS total_count
   FROM stickers s
   LEFT JOIN user_stickers us ON s.id = us.sticker_id AND us.user_id = $1
   JOIN selections sel ON s.selection_id = sel.id
   GROUP BY s.selection_id, sel.name, sel.flag_emoji
   ORDER BY sel.sort_order;
   ```

2. Criar componente `ProgressSummary` (`src/components/dashboard/ProgressSummary.tsx`):
   - Exibir % geral no topo (ex: "247 / 700 — 35%")
   - Barra de progresso geral
   - Lista de seleções com barra de progresso individual
   - Ordenar por menor % (seleções mais incompletas no topo)

3. Criar componente `TradeList` (`src/components/dashboard/TradeList.tsx`):
   - Listar todas as figurinhas onde `quantity_for_trade > 0`
   - Agrupar por seleção
   - Exibir código, nome e quantidade disponível para troca

4. Atualizar `DashboardPage` para exibir `ProgressSummary` e `TradeList`.

**Critério de aceite:** Dashboard exibe % de completude correto; TradeList lista apenas figurinhas marcadas para troca.

---

### Dia 5 — Testes de integração do core

**Tarefas:**

1. Testar fluxo completo manualmente:
   - Cadastrar usuário novo → álbum vazio → marcar 10 figurinhas → verificar progresso no dashboard
   - Marcar repetidas → verificar TradeList
   - Recarregar página → confirmar que estado persiste
2. Verificar performance: abrir DevTools, medir tempo de carregamento inicial do álbum. Se > 2s, adicionar paginação ou lazy loading por seleção.
3. Corrigir bugs encontrados.

**Critério de aceite:** fluxo completo funciona sem erros visíveis; dados persistem corretamente.

---

### Entregável da Semana 3

Coleção totalmente gerenciável: marcar/desmarcar figurinhas, controlar quantidades, visualizar progresso e lista de repetidas no dashboard.

---

## Semana 4 — Compartilhamento Público

**Meta:** qualquer pessoa com o link vê a coleção e as repetidas do usuário.

---

### Dia 1 — Rota SSR pública

**Tarefas:**

1. Criar `src/app/u/[slug]/page.tsx`:
   ```typescript
   // Server Component — dados carregados no servidor
   export default async function PublicShareView({ params }: { params: { slug: string } }) {
     const supabase = createServerClient(...);

     // Buscar usuário pelo slug
     const { data: user } = await supabase
       .from('users')
       .select('id, display_name, avatar_url, public_slug')
       .eq('public_slug', params.slug)
       .single();

     if (!user) notFound(); // Retorna 404

     // Buscar user_stickers
     const { data: userStickers } = await supabase
       .from('user_stickers')
       .select('*')
       .eq('user_id', user.id);

     // Calcular progresso para metadados
     const total = 700;
     const owned = userStickers?.filter(s => s.owned).length ?? 0;

     return <PublicAlbumView user={user} userStickers={userStickers} owned={owned} total={total} />;
   }
   ```

2. Criar `src/app/u/[slug]/trades/page.tsx` — mesmo padrão, mas renderiza apenas `TradeList`.

3. Gerar metadados Open Graph:
   ```typescript
   export async function generateMetadata({ params }) {
     // Buscar user pelo slug...
     return {
       title: `Álbum de ${user.display_name}`,
       description: `${owned}/${total} figurinhas (${Math.round(owned/total*100)}% completo)`,
       openGraph: {
         title: ...,
         description: ...,
         type: 'profile',
       }
     };
   }
   ```

**Critério de aceite:** acessar `/u/slug-existente` retorna dados corretos; `/u/slug-inexistente` retorna 404; metadados OG aparecem no `<head>`.

---

### Dia 2 — Modo read-only na view pública

**Tarefas:**

1. Criar `PublicAlbumView` component:
   - Recebe `isOwner: false` implicitamente (sempre read-only)
   - Todos os handlers de click/edição desabilitados (`pointer-events: none` ou `disabled`)
   - `QuantityBadge` ocultado (`quantity_for_trade` pode ser exibido como texto estático)
   - `StickerCard` em modo somente leitura: exibe estado mas não reage a cliques

2. Criar `ReadOnlyBadge` component:
   - Banner discreto no topo: "Você está vendo o álbum de [Nome]. Faça login para criar o seu."
   - Link para `/register`

3. **Proteção dupla no backend:** refinar política RLS para garantir que `public_read` não permita mutações (já implementado na Semana 1, mas verificar).

**Critério de aceite:** acessar `/u/slug` sem estar logado — todos os cards são visíveis mas nenhum click tem efeito; verificar no DevTools que nenhuma requisição PATCH é enviada.

---

### Dia 3 — TradeOfferCard e página de trocas

**Tarefas:**

1. Criar `TradeOfferCard` (`src/components/share/TradeOfferCard.tsx`):
   - Exibe seleção, figurinha, nome do jogador, quantidade disponível para troca
   - Design atraente — é o principal CTA para novos usuários

2. Implementar `/u/[slug]/trades/page.tsx`:
   - Filtrar `userStickers` onde `quantity_for_trade > 0`
   - Agrupar por seleção
   - Exibir lista de `TradeOfferCard`
   - Mensagem quando lista está vazia: "[Nome] não tem repetidas para troca no momento."

3. Adicionar link "Ver repetidas para troca" na view pública do álbum completo.

**Critério de aceite:** acessar `/u/slug/trades` exibe apenas figurinhas marcadas para troca, agrupadas por seleção.

---

### Dia 4 — ShareBanner no dashboard

**Tarefas:**

1. Criar `ShareBanner` (`src/components/share/ShareBanner.tsx`):
   - Exibido no dashboard do usuário autenticado
   - Mostra a URL pública: `https://[domínio]/u/[public_slug]`
   - Botão "Copiar link" com feedback visual (ícone de check após copiar)
   - Botão "Ver como visitante" — abre a URL pública em nova aba
   - Hint: "Compartilhe no WhatsApp para encontrar parceiros de troca"

2. Integrar `ShareBanner` no `DashboardPage`.

**Critério de aceite:** botão "Copiar link" copia URL correta para o clipboard; URL pública está acessível.

---

### Dia 5 — Testes de compartilhamento

**Tarefas:**

1. Testar fluxo completo de compartilhamento:
   - Usuário A cria conta, marca figurinhas
   - Usuário A copia link e abre em aba anônima
   - Verificar que dados aparecem corretos
   - Tentar enviar PATCH via DevTools como usuário anônimo — deve retornar erro RLS

2. Testar metadados OG: usar [opengraph.xyz](https://opengraph.xyz) para verificar preview.

3. Testar no WhatsApp: copiar link e colar no WhatsApp — verificar preview.

**Critério de aceite:** link compartilhado mostra preview correto no WhatsApp; usuário anônimo não consegue modificar dados.

---

### Entregável da Semana 4

Link público funcional. Qualquer pessoa com o link vê o álbum e as repetidas do usuário, sem conseguir modificar nada.

---

## Semana 5 — Polimento e UX

**Meta:** experiência pronta para usuários reais.

---

### Dia 1 — Busca e filtro

**Tarefas:**

1. Adicionar campo de busca na `AlbumPage`:
   - Input de texto: filtrar figurinhas por `player_name` ou `code`
   - Filtro é client-side (dados já estão no store/estado local)
   - Debounce de 200ms para não re-renderizar a cada keystroke
   - Exibir contador: "Mostrando X de Y figurinhas"

2. Adicionar filtros por estado:
   - Botões de filtro rápido: "Todas" | "Tenho" | "Faltam" | "Para troca"
   - Filtros combinam com a busca por texto

**Critério de aceite:** buscar "Vinicius" filtra corretamente; filtro "Para troca" mostra apenas figurinhas com `quantity_for_trade > 0`.

---

### Dia 2 — Responsividade mobile

**Tarefas:**

1. **Prioridade máxima** — a maioria dos usuários usará pelo celular.
2. `StickerCard` menor em mobile: grid de 4-5 colunas (vs 6-8 no desktop).
3. `SelectionNav`: scroll horizontal em mobile, sem overflow.
4. `QuantityBadge`: botões `+/-` maiores (touch target mínimo de 44x44px).
5. `ShareBanner`: botão "Copiar link" centralizado, fonte maior.
6. Testar em dispositivos reais: iPhone Safari, Android Chrome.
7. Verificar `viewport` meta tag e ausência de scroll horizontal indesejado.

**Critério de aceite:** todas as funcionalidades core funcionam em tela de 375px; nenhum elemento quebra ou fica inacessível.

---

### Dia 3 — Loading states e feedback visual

**Tarefas:**

1. Skeleton loading para `SelectionGrid` enquanto stickers carregam.
2. Spinner no `StickerCard` durante sincronização em background (ícone pequeno, não bloquear interação).
3. Toast de sucesso/erro para sincronizações (usar `sonner`):
   - Sucesso: silencioso (não poluir UI)
   - Erro: toast vermelho com "Erro ao salvar. Tente novamente."
4. Estado de loading na página de login/cadastro durante o submit.
5. Feedback no botão "Copiar link": ícone muda para ✓ por 2 segundos.

**Critério de aceite:** nenhuma ação fica sem feedback visual; erros de rede mostram toast de erro.

---

### Dia 4 — Configurações de perfil

**Tarefas:**

1. Criar `src/app/(app)/settings/page.tsx`:
   - Campos: `display_name`, `public_slug`, `avatar_url`
   - Validação do slug: apenas letras, números e hífens; mínimo 3 caracteres; máximo 30
   - Verificar disponibilidade do slug em tempo real (debounce + query `SELECT COUNT(*) FROM users WHERE public_slug = $1`)
   - Avatar: aceitar URL de imagem (sem upload de arquivo no MVP)

2. Criar `PATCH /api/user/profile` route:
   - Validar uniqueness do slug no servidor (além da validação client-side)
   - Retornar erro claro se slug já estiver em uso

3. Link para `/settings` no header do usuário autenticado.

**Critério de aceite:** usuário consegue alterar slug; novo slug passa a funcionar como URL pública; slug duplicado exibe erro antes do submit.

---

### Dia 5 — Tratamento de erros e estados vazios

**Tarefas:**

1. **Coleção vazia:** mensagem amigável no álbum quando nenhuma figurinha foi marcada ainda. Ex: "Clique nas figurinhas para marcar as que você tem!"
2. **Slug inválido:** página `/u/slug-que-nao-existe` exibe 404 customizado com link para `/register`.
3. **Erro de rede:** se `/api/my-collection` falhar, exibir mensagem de erro com botão "Tentar novamente".
4. **Sessão expirada:** se API retornar 401, redirecionar para `/login` automaticamente.
5. **Validação de formulários:** mensagens de erro inline nos formulários de cadastro e configurações.

**Critério de aceite:** todos os estados de erro têm mensagem útil e ação de recuperação; nenhuma tela fica em branco sem explicação.

---

### Entregável da Semana 5

App responsivo, com feedback visual em todas as ações, busca funcionando e página de configurações. Pronto para beta com usuários reais.

---

## Semana 6 — Deploy, Testes e Launch

**Meta:** MVP em produção estável e monitorado.

---

### Dia 1 — Deploy na Vercel

**Tarefas:**

1. Criar projeto na Vercel conectado ao repositório GitHub.
2. Configurar variáveis de ambiente de produção no painel da Vercel:
   ```
   NEXT_PUBLIC_SUPABASE_URL
   NEXT_PUBLIC_SUPABASE_ANON_KEY
   SUPABASE_SERVICE_ROLE_KEY   # apenas para uso server-side
   ```
3. Configurar domínio customizado (ex: `albumfigurinhas.com.br`).
4. Configurar `NEXTAUTH_URL` ou equivalente para o domínio de produção.
5. Atualizar URLs de redirect no Google OAuth Console para o domínio de produção.
6. Atualizar `Site URL` e `Redirect URLs` no Supabase Authentication settings.

**Critério de aceite:** deploy automático na Vercel funciona via push para `main`; domínio customizado resolve corretamente com HTTPS.

---

### Dia 2 — Testes end-to-end

**Tarefas:**

1. Testar fluxos críticos manualmente em produção:

   **Fluxo 1 — Cadastro:**
   - `/register` → preencher dados → verificar criação em `users` → logar
   
   **Fluxo 2 — Marcar figurinha:**
   - Logar → `/album` → selecionar seleção → marcar figurinha → verificar no banco → recarregar → confirmar persistência
   
   **Fluxo 3 — Compartilhamento:**
   - Marcar figurinhas → copiar link → abrir em aba anônima → verificar read-only → tentar PATCH → confirmar bloqueio
   
   **Fluxo 4 — Trocas:**
   - Marcar repetidas → `/dashboard` → verificar TradeList → acessar `/u/slug/trades` em modo anônimo

2. Testar em dispositivos móveis reais (não apenas simulador).

3. Registrar bugs encontrados e corrigir antes do launch.

**Critério de aceite:** todos os 4 fluxos passam sem erros em produção.

---

### Dia 3 — Monitoramento

**Tarefas:**

1. **Sentry** (erros):
   ```bash
   npm install @sentry/nextjs
   npx @sentry/wizard@latest -i nextjs
   ```
   - Configurar `SENTRY_DSN` nas variáveis de ambiente da Vercel
   - Testar: lançar erro intencional e verificar no dashboard do Sentry

2. **Vercel Analytics** (uso):
   ```bash
   npm install @vercel/analytics
   ```
   - Adicionar `<Analytics />` no `src/app/layout.tsx`

3. **Supabase Dashboard:** revisar queries mais lentas (aba "Database > Advisors") e adicionar índices se necessário.

**Critério de aceite:** erro de teste aparece no Sentry; pageviews aparecem no Vercel Analytics.

---

### Dia 4 — Segurança e rate limiting

**Tarefas:**

1. **Rate limiting nas API Routes:**
   - Instalar `@upstash/ratelimit` + `@upstash/redis` (tier gratuito do Upstash)
   - Limitar `PATCH /api/my-collection/[sticker_id]`: 60 requests/minuto por IP
   - Limitar `/api/user/profile`: 10 requests/minuto por IP
   - Retornar 429 com header `Retry-After` quando limite excedido

2. **Proteção contra enumeração de slugs:**
   - Rota `/u/[slug]` não deve revelar se slug existe ou não em erros genéricos
   - Usar sempre `404 Not Found` (nunca `403 Forbidden` para slugs inválidos)

3. **Validação de inputs:**
   - Revisar todas as API routes: confirmar que todos os inputs passam por Zod
   - Confirmar que nenhum input do usuário é interpolado diretamente em SQL (usar sempre queries parametrizadas do Supabase)

4. **Headers de segurança** em `next.config.js`:
   ```javascript
   headers: async () => [{
     source: '/(.*)',
     headers: [
       { key: 'X-Content-Type-Options', value: 'nosniff' },
       { key: 'X-Frame-Options', value: 'DENY' },
       { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
     ]
   }]
   ```

**Critério de aceite:** bombardear API com 100 requests rápidos retorna 429 após o limite; todos os inputs são validados com Zod.

---

### Dia 5 — Revisão final e launch

**Tarefas:**

1. **Revisão de performance:**
   - Lighthouse score no domínio de produção: alvo ≥ 85 em Performance e Acessibilidade
   - Verificar que imagens têm `alt` text
   - Verificar que controles interativos têm `aria-label`

2. **Checklist final:**
   - [ ] Cadastro e login funcionando em produção
   - [ ] Álbum carrega com todas as ~700 figurinhas
   - [ ] Marcar/desmarcar persiste
   - [ ] Contadores de repetidas funcionam
   - [ ] Link público acessível e read-only
   - [ ] Página de trocas funciona
   - [ ] Configurações de perfil salva
   - [ ] Sentry capturando erros
   - [ ] Analytics ativo
   - [ ] Rate limiting ativo
   - [ ] Mobile testado em dispositivo real

3. **Soft launch:**
   - Compartilhar com 5-10 pessoas de confiança para beta fechado
   - Monitorar Sentry e Supabase logs nas primeiras 24h
   - Definir canal de feedback (ex: grupo WhatsApp ou email)

**Critério de aceite:** checklist 100% completo; MVP em produção sem erros críticos nas primeiras horas.

---

### Entregável da Semana 6

MVP em produção, estável, monitorado e com as primeiras pessoas reais usando.

---

## Apêndice — Referências Rápidas

### Comandos úteis

```bash
# Subir ambiente local
npm run dev

# Verificar tipos TypeScript
npx tsc --noEmit

# Rodar linting
npm run lint

# Verificar build de produção localmente
npm run build && npm start
```

### Variáveis de ambiente necessárias

| Variável | Onde usar | Obrigatório |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | Client + Server | ✅ |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | Client + Server | ✅ |
| `SUPABASE_SERVICE_ROLE_KEY` | Apenas Server | ✅ |
| `SENTRY_DSN` | Server | Semana 6 |
| `UPSTASH_REDIS_REST_URL` | Server | Semana 6 |
| `UPSTASH_REDIS_REST_TOKEN` | Server | Semana 6 |

### Dependências por semana

| Semana | Pacotes |
|---|---|
| 1 | `@supabase/supabase-js`, `@supabase/ssr` |
| 2 | `zustand` |
| 3 | `zod`, `sonner` |
| 4 | — |
| 5 | — |
| 6 | `@sentry/nextjs`, `@vercel/analytics`, `@upstash/ratelimit`, `@upstash/redis` |

---

*Documento gerado a partir da arquitetura de referência. Atualizar conforme decisões de implementação evoluem.*
