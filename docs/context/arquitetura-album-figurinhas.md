# Arquitetura: Álbum de Figurinhas Copa do Mundo

> Documento de referência técnica — Engenharia de Software Sênior / Arquitetura de Soluções

---

## Sumário

1. [Stack Tecnológica](#1-stack-tecnológica)
2. [Modelagem de Dados](#2-modelagem-de-dados)
3. [Arquitetura de Componentes (Frontend)](#3-arquitetura-de-componentes-frontend)
4. [Fluxo de Compartilhamento](#4-fluxo-de-compartilhamento)
5. [Roadmap MVP — 6 Semanas](#5-roadmap-mvp--6-semanas)
6. [Decisões Arquiteturais-Chave](#6-decisões-arquiteturais-chave)

---

## 1. Stack Tecnológica

| Camada | Tecnologia | Justificativa |
|---|---|---|
| Frontend | Next.js 14 (App Router) + TypeScript | SSR para página pública, CSR para álbum interativo, deploy simples na Vercel |
| Backend/API | Next.js API Routes | Elimina serviço separado no MVP; fácil migrar para FastAPI depois |
| Banco de dados | PostgreSQL via Supabase | Auth integrada, Row-Level Security, tier gratuito suficiente |
| Autenticação | Supabase Auth | Email/senha + Google OAuth, sem custo adicional |
| Estado global | Zustand | Leve, sem boilerplate, ideal para optimistic updates |
| Deploy | Vercel + Supabase | Custo zero até escala relevante |

---

## 2. Modelagem de Dados

### Tabelas

#### `users`
| Coluna | Tipo | Observação |
|---|---|---|
| `id` | `uuid` | PK, gerado pelo Supabase Auth |
| `email` | `string` | Único |
| `username` | `string` | Único |
| `display_name` | `string` | Nome exibido publicamente |
| `avatar_url` | `string` | URL da foto de perfil |
| `public_slug` | `string` | UK — base da URL pública (`/u/joao-silva`) |
| `created_at` | `timestamp` | — |

#### `selections`
Pré-populada — representa cada seleção/país do álbum.

| Coluna | Tipo | Observação |
|---|---|---|
| `id` | `int` | PK |
| `name` | `string` | Ex: "Brasil", "Argentina" |
| `flag_emoji` | `string` | Ex: 🇧🇷 |
| `sort_order` | `int` | Ordem no álbum físico |

#### `stickers`
Pré-populada via seed (CSV → SQL). ~700 registros.

| Coluna | Tipo | Observação |
|---|---|---|
| `id` | `int` | PK |
| `selection_id` | `int` | FK → `selections` |
| `code` | `string` | Ex: "BRA-1" |
| `player_name` | `string` | Nome do jogador |
| `position` | `string` | Ex: "Goleiro" |
| `album_page` | `int` | Página no álbum físico |
| `album_position` | `int` | Posição na grade da página |

#### `user_stickers`
Tabela central — registra o estado de cada figurinha por usuário.

| Coluna | Tipo | Observação |
|---|---|---|
| `id` | `uuid` | PK |
| `user_id` | `uuid` | FK → `users` |
| `sticker_id` | `int` | FK → `stickers` |
| `owned` | `bool` | Possui a figurinha? |
| `quantity_owned` | `int` | Total que possui |
| `quantity_for_trade` | `int` | Quantas estão disponíveis para troca |
| `updated_at` | `timestamp` | — |

### Relações

```
users          ||--o{  user_stickers  : "coleciona"
selections     ||--o{  stickers       : "agrupa"
stickers       ||--o{  user_stickers  : "referenciada por"
```

### Decisões de design

- `public_slug` em `users` é a chave do sistema de compartilhamento — gerado automaticamente no cadastro a partir do `username`, alterável nas configurações.
- `user_stickers` separa `quantity_owned` e `quantity_for_trade` para permitir "tenho 3, 2 para troca" sem ambiguidade.
- `stickers` é dado de seed — não é gerado por usuário. `album_page` e `album_position` permitem renderizar o layout visual idêntico ao álbum físico.

---

## 3. Arquitetura de Componentes (Frontend)

### Páginas (rotas)

| Componente | Rota | Tipo de renderização |
|---|---|---|
| `LoginPage` | `/login`, `/register` | CSR |
| `DashboardPage` | `/dashboard` | CSR (autenticado) |
| `AlbumPage` | `/album` | CSR (autenticado) |
| `PublicShareView` | `/u/[slug]` | SSR (público, read-only) |

### Componentes de layout

- **`ProgressSummary`** — exibe % de completude geral e por seleção; fica no Dashboard.
- **`TradeList`** — lista consolidada de todas as figurinhas marcadas para troca.
- **`SelectionNav`** — tabs de navegação entre seleções (países), visualmente idênticas ao álbum.
- **`AlbumSpread`** — renderiza a grade visual de uma página do álbum.

### Componentes atômicos

- **`StickerCard`** — unidade visual de cada figurinha. Três estados visuais: `owned` (possuída), `repeated` (repetida), `missing` (faltando). Toggle de estado via click.
- **`QuantityBadge`** — controles `+/-` para incrementar/decrementar a quantidade de repetidas.
- **`SelectionGrid`** — layout fiel ao álbum físico, usando `album_page` e `album_position` do banco.
- **`StickerTooltip`** — exibe nome do jogador, posição e código ao passar o mouse.

### Componentes do compartilhamento

- **`ShareBanner`** — exibido no dashboard do dono; botão "copiar link" para o `public_slug`.
- **`ReadOnlyBadge`** — aviso visual na `PublicShareView` indicando que é somente leitura.
- **`TradeOfferCard`** — card exibindo as figurinhas disponíveis para troca do usuário visitado.

### Estado global (Zustand)

```ts
interface CollectionStore {
  stickers: Record<number, UserSticker>;
  toggleOwned: (stickerId: number) => void;       // optimistic update
  setQuantity: (stickerId: number, qty: number) => void;
  syncWithServer: (stickerId: number) => Promise<void>;
}
```

Cada toggle faz um **optimistic update** local e sincroniza com a API em background — a interface nunca trava esperando resposta do servidor.

---

## 4. Fluxo de Compartilhamento

### Estrutura de URL

```
/u/[public_slug]          → álbum completo (read-only)
/u/[public_slug]/trades   → somente figurinhas para troca
```

Exemplo: `/u/joao-silva` e `/u/joao-silva/trades`

### Geração do slug

`public_slug` é gerado automaticamente no cadastro a partir do `username` (sanitizado para URL). O usuário pode alterar nas configurações do perfil. Deve ser único — validação via `UNIQUE CONSTRAINT` no banco.

### Regras de permissão (Row-Level Security — Supabase)

```sql
-- Usuário autenticado vê e edita apenas seus próprios dados
CREATE POLICY "owner_write" ON user_stickers
  FOR ALL USING (auth.uid() = user_id);

-- Qualquer pessoa (inclusive anônima) pode ler via slug
CREATE POLICY "public_read" ON user_stickers
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM users
      WHERE users.id = user_stickers.user_id
      AND users.public_slug = current_setting('request.path_slug', true)
    )
  );
```

### Proteção em dupla camada

1. **Frontend:** `PublicShareView` recebe a prop `isOwner: boolean`. Quando `false`, todos os handlers de click/edição são desabilitados e os controles de quantidade ficam ocultos.
2. **Backend:** A RLS do Supabase rejeita qualquer mutação (`INSERT`, `UPDATE`, `DELETE`) que não venha do dono autenticado — independente do que o frontend envie.

### Renderização SSR para a página pública

A rota `/u/[slug]` usa Server-Side Rendering para:
- **SEO:** Metadados do perfil indexáveis (`og:title`, `og:description` com nome e % de completude).
- **Performance:** Dados carregados no servidor, página entregue pronta ao visitante.

---

## 5. Roadmap MVP — 6 Semanas

### Semana 1 — Fundação e autenticação

**Objetivo:** infraestrutura base funcionando.

- Setup do projeto Next.js + TypeScript + Supabase
- Schema do banco de dados + seed das ~700 figurinhas (CSV → SQL)
- Fluxo de cadastro e login (email + Google OAuth via Supabase Auth)
- Geração automática do `public_slug` no cadastro
- Configuração de Row-Level Security básica

**Entregável:** usuário consegue se cadastrar, logar e persistir sessão.

---

### Semana 2 — Core do álbum — visualização

**Objetivo:** usuário vê o álbum completo.

- API routes: `GET /api/stickers?selection_id=` e `GET /api/my-collection`
- Componentes `SelectionNav`, `AlbumSpread` e `SelectionGrid`
- `StickerCard` com 3 estados visuais: possuída / repetida / faltando
- Zustand store para estado local da coleção

**Entregável:** usuário vê o álbum completo organizado por seleções.

---

### Semana 3 — Interação — marcar e contar

**Objetivo:** funcionalidade core completa.

- API route: `PATCH /api/my-collection/[sticker_id]` (campos: `owned`, `quantity_owned`, `quantity_for_trade`)
- Toggle de "possuída" com optimistic update no `StickerCard`
- `QuantityBadge` com controles `+/-` para figurinhas repetidas
- `ProgressSummary` no Dashboard (% geral + por seleção)

**Entregável:** funcionalidade core completa — coleção totalmente gerenciável.

---

### Semana 4 — Compartilhamento público

**Objetivo:** link público funcional.

- Rota SSR `/u/[slug]` — busca dados server-side para SEO e performance
- `PublicShareView` com modo read-only completo (prop `isOwner: false`)
- `TradeOfferCard` — lista das figurinhas marcadas para troca
- `ShareBanner` com botão "copiar link" no dashboard do usuário
- Metadados Open Graph para preview ao compartilhar no WhatsApp/redes sociais

**Entregável:** qualquer pessoa com o link vê a coleção e repetidas.

---

### Semana 5 — Polimento e UX

**Objetivo:** experiência pronta para usuários reais.

- Busca/filtro de figurinhas por nome ou número dentro do álbum
- Responsividade mobile (prioridade — maioria usará pelo celular)
- Loading states e feedback visual para todas as ações
- Página de configurações: alterar slug, nome de exibição, avatar
- Tratamento de erros e estados vazios (coleção vazia, slug inválido)

**Entregável:** app pronto para beta com usuários reais.

---

### Semana 6 — Deploy, testes e launch

**Objetivo:** MVP em produção estável.

- Deploy na Vercel + domínio customizado
- Testes end-to-end dos fluxos críticos (auth → marcar figurinha → share)
- Monitoramento com Sentry (erros) e Vercel Analytics (uso)
- Rate limiting nas API routes para evitar abuso
- Revisão de segurança: validação de inputs, proteção contra enumeração de slugs

**Entregável:** MVP em produção, estável e monitorado.

---

## 6. Decisões Arquiteturais-Chave

### Por que não um backend Python separado?

No MVP, as API routes do Next.js são suficientes e eliminam um serviço para deployar e manter. Se o projeto crescer e precisar de lógica mais complexa (ex: matchmaking de trocas, notificações), migrar para FastAPI é simples — as interfaces já estarão bem definidas via tipos TypeScript.

### Por que Supabase e não Firebase?

PostgreSQL é relacional, o que é natural para este domínio: figurinha pertence a seleção, usuário tem muitas figurinhas, seleção tem muitas figurinhas. Row-Level Security resolve autenticação + permissões em uma única camada, sem lógica duplicada no backend.

### O seed das figurinhas é crítico

O trabalho de dados mais importante da Semana 1. Garantir que `album_page` e `album_position` estejam corretos em `stickers` é o que permite o layout visual fiel ao álbum físico. Recomendação: mapear manualmente uma seleção inteira (ex: Brasil) antes de automatizar o restante, para validar o schema contra o álbum real.

### Optimistic updates para fluidez

Marcar uma figurinha não deve esperar resposta do servidor. O Zustand atualiza o estado local imediatamente e a sincronização acontece em background. Em caso de erro, o estado é revertido com feedback visual discreto (toast de erro).

### Escalabilidade futura (fora do MVP)

Caso o produto cresça, as extensões naturais são:
- **Semana 7+:** Sistema de busca de parceiros de troca (quem tem o que você precisa e precisa o que você tem) — sem chat, apenas uma listagem pública.
- **Semana 9+:** Notificações por email quando alguém visita sua página de trocas.
- **Semana 12+:** Migração do backend para FastAPI se a lógica de negócio crescer além das API routes.

---

*Documento gerado como referência de arquitetura para o MVP. Revisar e atualizar conforme o desenvolvimento avança.*
