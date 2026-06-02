# Arquitetura de Pastas — Álbum de Figurinhas

> Organização baseada em **Clean Architecture**, **DRY** e **separação de responsabilidades**. Cada pasta tem uma responsabilidade única e bem definida.

---

## Princípios adotados

- **Separação de camadas:** `domain` → `application` → `infrastructure` → `presentation`
- **DRY:** lógica de negócio em um único lugar (`domain/`), reutilizada por toda a aplicação
- **Dependency Inversion:** componentes dependem de interfaces, não de implementações concretas
- **Co-location:** cada feature carrega seus próprios tipos, hooks e componentes — sem pastas gigantes por tipo
- **Single Responsibility:** um arquivo = uma responsabilidade

---

## Estrutura completa

```
album-figurinhas/
├── src/
│   │
│   ├── app/                          # Next.js App Router — apenas roteamento e páginas
│   │   ├── (auth)/                   # Route Group: sem layout autenticado
│   │   │   ├── login/
│   │   │   │   └── page.tsx
│   │   │   ├── register/
│   │   │   │   └── page.tsx
│   │   │   └── layout.tsx            # Layout minimalista (logo + fundo)
│   │   │
│   │   ├── (app)/                    # Route Group: layout com header/nav
│   │   │   ├── dashboard/
│   │   │   │   └── page.tsx
│   │   │   ├── album/
│   │   │   │   └── page.tsx
│   │   │   ├── settings/
│   │   │   │   └── page.tsx
│   │   │   └── layout.tsx            # Header + verificação de sessão server-side
│   │   │
│   │   ├── u/                        # Rotas públicas (SSR)
│   │   │   └── [slug]/
│   │   │       ├── page.tsx          # Álbum público read-only
│   │   │       ├── trades/
│   │   │       │   └── page.tsx      # Figurinhas para troca
│   │   │       └── opengraph-image.tsx # OG image dinâmica
│   │   │
│   │   ├── api/                      # API Routes — só entrada/saída HTTP
│   │   │   ├── stickers/
│   │   │   │   └── route.ts
│   │   │   ├── selections/
│   │   │   │   └── route.ts
│   │   │   ├── my-collection/
│   │   │   │   ├── route.ts          # GET (lista), POST (bulk)
│   │   │   │   ├── [sticker_id]/
│   │   │   │   │   └── route.ts      # PATCH (upsert individual)
│   │   │   │   └── progress/
│   │   │   │       └── route.ts      # GET (stats por seleção)
│   │   │   └── user/
│   │   │       └── profile/
│   │   │           └── route.ts      # PATCH (atualizar perfil)
│   │   │
│   │   ├── auth/
│   │   │   └── callback/
│   │   │       └── route.ts          # OAuth callback (Supabase)
│   │   │
│   │   ├── layout.tsx                # Root layout (fonts, providers, analytics)
│   │   ├── not-found.tsx
│   │   └── error.tsx
│   │
│   ├── domain/                       # ★ Núcleo — zero dependências externas
│   │   ├── entities/                 # Tipos puros do negócio
│   │   │   ├── sticker.ts            # type Sticker, StickerState enum
│   │   │   ├── selection.ts          # type Selection
│   │   │   ├── user-sticker.ts       # type UserSticker, regras de negócio
│   │   │   └── user.ts               # type User, type PublicProfile
│   │   │
│   │   ├── value-objects/            # Objetos imutáveis com validação
│   │   │   ├── public-slug.ts        # Slug: validação, geração, sanitização
│   │   │   └── sticker-quantity.ts   # StickerQuantity: min 0, trade ≤ owned
│   │   │
│   │   └── rules/                    # Regras de negócio puras (sem I/O)
│   │       ├── sticker-state.ts      # getStickerState(userSticker): StickerState
│   │       ├── collection-progress.ts# calcProgress(stickers[]): ProgressStats
│   │       └── trade-eligibility.ts  # canMarkForTrade(qty_owned, qty_trade): bool
│   │
│   ├── application/                  # Casos de uso — orquestram domain + infra
│   │   ├── use-cases/
│   │   │   ├── collection/
│   │   │   │   ├── toggle-sticker.ts       # toggleOwned + optimistic update
│   │   │   │   ├── update-quantity.ts      # setQuantity + validação
│   │   │   │   └── mark-for-trade.ts       # setForTrade + validação cruzada
│   │   │   ├── auth/
│   │   │   │   ├── register-user.ts        # cadastro + geração de slug
│   │   │   │   └── update-profile.ts       # atualizar slug + display_name
│   │   │   └── sharing/
│   │   │       └── get-public-album.ts     # buscar álbum por slug (server-side)
│   │   │
│   │   └── ports/                    # Interfaces (Dependency Inversion)
│   │       ├── collection.repository.ts    # interface ICollectionRepository
│   │       ├── sticker.repository.ts       # interface IStickerRepository
│   │       └── user.repository.ts          # interface IUserRepository
│   │
│   ├── infrastructure/               # Implementações concretas (Supabase, etc.)
│   │   ├── supabase/
│   │   │   ├── client.ts             # createBrowserClient (singleton)
│   │   │   ├── server.ts             # createServerClient (por request)
│   │   │   └── middleware.ts         # refresh de sessão
│   │   │
│   │   ├── repositories/             # Implementam as ports do application/
│   │   │   ├── supabase-collection.repository.ts
│   │   │   ├── supabase-sticker.repository.ts
│   │   │   └── supabase-user.repository.ts
│   │   │
│   │   └── http/
│   │       ├── rate-limiter.ts       # Upstash rate limiting
│   │       └── api-response.ts       # helpers: ok(), error(), unauthorized()
│   │
│   ├── presentation/                 # Componentes React — apenas UI
│   │   │
│   │   ├── features/                 # Componentes por feature (co-located)
│   │   │   ├── album/
│   │   │   │   ├── AlbumPage.tsx         # Orquestrador da página
│   │   │   │   ├── SelectionNav.tsx      # Tabs de seleções
│   │   │   │   ├── AlbumSpread.tsx       # Página dupla do álbum
│   │   │   │   ├── SelectionGrid.tsx     # Grade de figurinhas
│   │   │   │   ├── StickerCard.tsx       # Unidade visual de figurinha
│   │   │   │   ├── StickerTooltip.tsx    # Tooltip ao hover
│   │   │   │   ├── QuantityBadge.tsx     # Controles +/- de quantidade
│   │   │   │   └── AlbumSearch.tsx       # Filtro/busca de figurinhas
│   │   │   │
│   │   │   ├── dashboard/
│   │   │   │   ├── DashboardPage.tsx
│   │   │   │   ├── ProgressSummary.tsx   # % geral + por seleção
│   │   │   │   └── TradeList.tsx         # Figurinhas marcadas para troca
│   │   │   │
│   │   │   ├── sharing/
│   │   │   │   ├── PublicAlbumView.tsx   # View read-only do álbum
│   │   │   │   ├── ShareBanner.tsx       # Banner com botão copiar link
│   │   │   │   ├── ReadOnlyBadge.tsx     # Aviso de modo read-only
│   │   │   │   └── TradeOfferCard.tsx    # Card de figurinhas para troca
│   │   │   │
│   │   │   ├── auth/
│   │   │   │   ├── LoginForm.tsx
│   │   │   │   ├── RegisterForm.tsx
│   │   │   │   └── OAuthButton.tsx       # Botão Google OAuth
│   │   │   │
│   │   │   └── settings/
│   │   │       ├── SettingsPage.tsx
│   │   │       ├── ProfileForm.tsx       # display_name + slug + avatar
│   │   │       └── SlugAvailability.tsx  # Check em tempo real
│   │   │
│   │   ├── shared/                   # Componentes genéricos reutilizáveis
│   │   │   ├── ui/                   # Primitivos visuais sem lógica de negócio
│   │   │   │   ├── Button.tsx
│   │   │   │   ├── Input.tsx
│   │   │   │   ├── ProgressBar.tsx
│   │   │   │   ├── Skeleton.tsx
│   │   │   │   ├── Toast.tsx
│   │   │   │   └── Badge.tsx
│   │   │   │
│   │   │   └── layout/
│   │   │       ├── Header.tsx
│   │   │       ├── PageContainer.tsx
│   │   │       └── EmptyState.tsx    # Estado vazio reutilizável
│   │   │
│   │   └── providers/
│   │       └── AppProviders.tsx      # Zustand + Sonner + futuros providers
│   │
│   ├── stores/                       # Estado global (Zustand)
│   │   ├── collection.store.ts       # Estado da coleção + optimistic updates
│   │   └── ui.store.ts               # Estado de UI (loading, modais, etc.)
│   │
│   ├── hooks/                        # Custom hooks (lógica React reutilizável)
│   │   ├── useCollection.ts          # Wrapper do collection store com derivações
│   │   ├── useProgress.ts            # Cálculo de progresso (memoizado)
│   │   ├── useSlugAvailability.ts    # Debounced check de slug único
│   │   ├── useClipboard.ts           # Copiar link com feedback
│   │   └── useOptimisticSync.ts      # Padrão genérico de optimistic update
│   │
│   ├── lib/                          # Utilitários puros — sem side effects
│   │   ├── slug.ts                   # generateSlug(), validateSlug()
│   │   ├── format.ts                 # formatPercent(), formatCount()
│   │   └── cn.ts                     # classnames helper (clsx + tailwind-merge)
│   │
│   ├── types/                        # Re-exports centralizados de tipos
│   │   └── index.ts                  # Reexporta domain/entities para conveniência
│   │
│   └── middleware.ts                 # Next.js middleware (refresh de sessão)
│
├── public/
│   └── icons/                        # Ícones SVG estáticos
│
├── supabase/
│   ├── migrations/                   # Arquivos SQL de migração (versionados)
│   │   ├── 001_create_tables.sql
│   │   ├── 002_rls_policies.sql
│   │   ├── 003_triggers.sql
│   │   └── 004_indexes.sql
│   └── seed/
│       ├── stickers.csv              # Dados das ~700 figurinhas
│       └── seed.sql                  # Script de seed gerado do CSV
│
├── .env.local                        # Variáveis locais (não commitar)
├── .env.example                      # Template das variáveis necessárias
├── next.config.js
├── tailwind.config.ts
└── tsconfig.json
```

---

## Responsabilidades por camada

### `domain/` — O coração da aplicação

Não importa nada externo. Contém apenas TypeScript puro.

```
domain/entities/      → tipos que representam o negócio
domain/value-objects/ → tipos com validação embutida
domain/rules/         → funções puras que implementam regras
```

**Exemplo prático:** a regra "quantidade para troca não pode exceder quantidade possuída" vive em `domain/rules/trade-eligibility.ts`, não espalhada em componentes e API routes.

---

### `application/` — Casos de uso

Orquestra `domain/` e chama `infrastructure/` **via interfaces** (`ports/`). Nunca importa Supabase diretamente.

```
application/use-cases/ → o que o sistema pode fazer
application/ports/     → contratos que a infra deve cumprir
```

---

### `infrastructure/` — Detalhes técnicos

Implementa as `ports/` com Supabase. Se trocar o banco, só muda esta camada.

```
infrastructure/repositories/ → implementam ICollectionRepository, etc.
infrastructure/http/         → helpers de resposta HTTP, rate limiting
```

---

### `presentation/` — Interface do usuário

Componentes React organizados por **feature**, não por tipo. Um componente só sabe renderizar e chamar hooks — nunca acessa o banco diretamente.

```
presentation/features/  → agrupados por funcionalidade (album, dashboard, etc.)
presentation/shared/    → componentes sem lógica de negócio
presentation/providers/ → configuração de contextos globais
```

---

### `app/` — Roteamento Next.js

Páginas e API Routes são **delegadores**: recebem a requisição, chamam o caso de uso correto e retornam a resposta. Zero lógica de negócio aqui.

---

## Regras de importação

Para manter as camadas isoladas, siga esta hierarquia — camadas superiores podem importar camadas inferiores, nunca o contrário:

```
app/ → presentation/ → stores/ → application/ → domain/
                                ↑
                         infrastructure/
                        (implementa ports)
```

**Proibido:**
- `domain/` importar qualquer outra camada
- `application/` importar `infrastructure/` diretamente (usar `ports/`)
- Componentes React (`presentation/`) importar repositórios diretamente

---

## Convenções de nomenclatura

| Padrão | Arquivo | Exemplo |
|---|---|---|
| PascalCase | Componentes React | `StickerCard.tsx` |
| kebab-case | Utilitários, hooks, stores | `collection.store.ts` |
| kebab-case | Entidades, regras | `user-sticker.ts` |
| kebab-case sufixado | Repositórios | `supabase-collection.repository.ts` |
| UPPER_SNAKE | Constantes | `MAX_TRADE_QUANTITY` |

---

## Co-location de feature vs. pasta global

**Regra prática:** se um arquivo é usado em **mais de uma feature**, vai para `shared/` ou `hooks/`. Se é usado em **apenas uma feature**, fica dentro da pasta da feature.

```
❌  src/components/StickerCard.tsx     (pasta global "components")
✅  src/presentation/features/album/StickerCard.tsx  (co-located)

❌  src/hooks/useAlbumSearch.ts        (hook específico de feature na pasta global)
✅  src/presentation/features/album/AlbumSearch.tsx  (hook inline no componente)

✅  src/hooks/useOptimisticSync.ts     (reutilizado em múltiplas features → global)
✅  src/presentation/shared/ui/Button.tsx  (primitivo sem contexto → shared)
```

---

*Documento de referência de arquitetura. Revisar conforme o projeto evolui.*
