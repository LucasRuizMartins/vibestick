# Álbum de Figurinhas 🏆

Projeto de Álbum de Figurinhas Virtual desenvolvido utilizando **Next.js (App Router)** com **TypeScript** e integrado ao **Supabase**. 
O Projeto é simplesmente uma brincadeira de estudos de alguns amigos que decidiram tentar entender até onde o vibe coding consegue ir, não tem qualquer interesse em comercialização, o objetivo principal é apenas entender problemas de estrutura e escalar de distribuição de uma pseudo rede social

A estrutura do projeto é fundamentada nos princípios de **Clean Architecture**, promovendo desacoplamento de código, testabilidade, co-location de componentes visuais e separação clara de responsabilidades.

---

## 📐 Princípios de Arquitetura

- **Separação de Camadas**: `domain` (regra puras) → `application` (casos de uso/portas) → `infrastructure` (Supabase/I/O) → `presentation` (UI React).
- **DRY (Don't Repeat Yourself)**: Lógica centralizada no domínio e reutilizada onde aplicável.
- **Dependency Inversion**: Camadas superiores definem contratos (`ports/`) e a infraestrutura os implementa.
- **Co-location**: Componentes de UI, estilos e layouts ficam juntos na sua respectiva feature em `presentation/features/`.
- **Single Responsibility**: Cada arquivo possui uma responsabilidade única e bem definida.

---

## 📁 Estrutura de Pastas e Arquivos

Abaixo está o mapeamento detalhado da estrutura do projeto:

```
album-figurinhas/
├── docs/                             # Documentação do projeto e contexto
│   └── context/
│       ├── arquitetura-album-figurinhas.md
│       ├── arquitetura-pastas.md     # Documento de referência desta estrutura
│       ├── implementacao-album-figurinhas.md
│       └── skills-matrix.md          # Matriz de competências
│
├── specs/                            # Especificações técnicas e funcionais
│
├── src/                              # Código fonte principal da aplicação
│   ├── app/                          # Next.js App Router — roteamento, páginas e layouts
│   │   ├── (auth)/                   # Grupo de rotas não-autenticadas (Auth)
│   │   │   ├── login/
│   │   │   │   └── page.tsx          # Tela de login
│   │   │   ├── register/
│   │   │   │   └── page.tsx          # Tela de cadastro
│   │   │   └── layout.tsx            # Layout básico de autenticação
│   │   │
│   │   ├── (app)/                    # Grupo de rotas autenticadas (Aplicação principal)
│   │   │   ├── dashboard/
│   │   │   │   └── page.tsx          # Dashboard principal do usuário
│   │   │   ├── album/
│   │   │   │   └── page.tsx          # Visualização interativa do álbum
│   │   │   ├── settings/
│   │   │   │   └── page.tsx          # Configurações do perfil
│   │   │   └── layout.tsx            # Layout com Header e Navegação global
│   │   │
│   │   ├── u/                        # Rotas SSR públicas (Acesso externo)
│   │   │   └── [slug]/
│   │   │       ├── page.tsx          # Álbum público de um usuário (read-only)
│   │   │       ├── trades/
│   │   │       │   └── page.tsx      # Lista de figurinhas para troca
│   │   │       └── opengraph-image.tsx # OG image dinâmica para compartilhamento
│   │   │
│   │   ├── api/                      # Next.js API Routes — HTTP request controllers
│   │   │   ├── stickers/
│   │   │   │   └── route.ts          # Endpoint para listagem de figurinhas
│   │   │   ├── selections/
│   │   │   │   └── route.ts          # Endpoint de listagem de seleções
│   │   │   ├── my-collection/
│   │   │   │   ├── route.ts          # Endpoints GET e POST (bulk) da coleção do usuário
│   │   │   │   ├── [sticker_id]/
│   │   │   │   │   └── route.ts      # Endpoint PATCH para atualizar uma figurinha
│   │   │   │   └── progress/
│   │   │   │       └── route.ts      # Progresso da coleção do usuário
│   │   │   └── user/
│   │   │       └── profile/
│   │   │           └── route.ts      # Endpoint PATCH para dados cadastrais do perfil
│   │   │
│   │   ├── auth/
│   │   │   └── callback/
│   │   │       └── route.ts          # Callback para OAuth do Supabase
│   │   │
│   │   ├── layout.tsx                # Root layout global (fontes, providers e analytics)
│   │   ├── not-found.tsx             # Página 404 personalizada
│   │   └── error.tsx                 # Limite de erro global
│   │
│   ├── domain/                       # Camada de Domínio — Lógica de negócio pura (zero dependências)
│   │   ├── entities/                 # Entidades de negócio (Interfaces/Types TS)
│   │   │   ├── sticker.ts
│   │   │   ├── selection.ts
│   │   │   ├── user-sticker.ts
│   │   │   └── user.ts
│   │   ├── value-objects/            # Objetos de valor com validações acopladas
│   │   │   ├── public-slug.ts
│   │   │   └── sticker-quantity.ts
│   │   └── rules/                    # Regras de negócio funcionais puras (sem I/O)
│   │       ├── sticker-state.ts      # Cálculo visual do estado do cromo
│   │       ├── collection-progress.ts# Cálculo de progresso de completude
│   │       └── trade-eligibility.ts  # Validação de regras para troca
│   │
│   ├── application/                  # Camada de Aplicação — Casos de uso da aplicação
│   │   ├── use-cases/                # Casos de uso orquestrando domínio e interfaces de infra
│   │   │   ├── collection/
│   │   │   │   ├── toggle-sticker.ts
│   │   │   │   ├── update-quantity.ts
│   │   │   │   └── mark-for-trade.ts
│   │   │   ├── auth/
│   │   │   │   ├── register-user.ts
│   │   │   │   └── update-profile.ts
│   │   │   └── sharing/
│   │   │       └── get-public-album.ts
│   │   └── ports/                    # Interfaces (Inversão de Dependência)
│   │       ├── collection.repository.ts
│   │       ├── sticker.repository.ts
│   │       └── user.repository.ts
│   │
│   ├── infrastructure/               # Camada de Infraestrutura — Detalhes técnicos e I/O
│   │   ├── supabase/                 # Integração direta com Supabase
│   │   │   ├── client.ts             # Cliente browser (singleton)
│   │   │   ├── server.ts             # Cliente SSR (por request)
│   │   │   └── middleware.ts         # Middleware para refrescar sessões de autenticação
│   │   ├── repositories/             # Implementações das ports (interfaces) utilizando Supabase
│   │   │   ├── supabase-collection.repository.ts
│   │   │   ├── supabase-sticker.repository.ts
│   │   │   └── supabase-user.repository.ts
│   │   └── http/                     # Conexões e formatadores HTTP
│   │       ├── rate-limiter.ts       # Limitador de requisições (ex: Upstash)
│   │       └── api-response.ts       # Helpers padronizados para retorno de API
│   │
│   ├── presentation/                 # Camada de Apresentação — Componentes React de UI
│   │   ├── features/                 # Componentes divididos por feature (Co-location)
│   │   │   ├── album/                # Interface do Álbum
│   │   │   │   ├── AlbumPage.tsx
│   │   │   │   ├── SelectionNav.tsx
│   │   │   │   ├── AlbumSpread.tsx
│   │   │   │   ├── SelectionGrid.tsx
│   │   │   │   ├── StickerCard.tsx
│   │   │   │   ├── StickerTooltip.tsx
│   │   │   │   ├── QuantityBadge.tsx
│   │   │   │   └── AlbumSearch.tsx
│   │   │   ├── dashboard/            # Interface do Dashboard
│   │   │   │   ├── DashboardPage.tsx
│   │   │   │   ├── ProgressSummary.tsx
│   │   │   │   └── TradeList.tsx
│   │   │   ├── sharing/              # Visualização de compartilhamento público
│   │   │   │   ├── PublicAlbumView.tsx
│   │   │   │   ├── ShareBanner.tsx
│   │   │   │   ├── ReadOnlyBadge.tsx
│   │   │   │   └── TradeOfferCard.tsx
│   │   │   ├── auth/                 # Interface de autenticação
│   │   │   │   ├── LoginForm.tsx
│   │   │   │   ├── RegisterForm.tsx
│   │   │   │   └── OAuthButton.tsx
│   │   │   └── settings/             # Interface de configurações de perfil
│   │   │       ├── SettingsPage.tsx
│   │   │       ├── ProfileForm.tsx
│   │   │       └── SlugAvailability.tsx
│   │   │
│   │   ├── shared/                   # Componentes reutilizáveis globais (sem lógica de negócio)
│   │   │   ├── ui/                   # Primitivos estéticos (ex: Botões, Inputs, Badges)
│   │   │   │   ├── Button.tsx
│   │   │   │   ├── Input.tsx
│   │   │   │   ├── ProgressBar.tsx
│   │   │   │   ├── Skeleton.tsx
│   │   │   │   ├── Toast.tsx
│   │   │   │   └── Badge.tsx
│   │   │   └── layout/               # Componentes estruturais (ex: Header, PageContainer)
│   │   │       ├── Header.tsx
│   │   │       ├── PageContainer.tsx
│   │   │       └── EmptyState.tsx
│   │   └── providers/                # Contextos globais e providers da aplicação
│   │       └── AppProviders.tsx
│   │
│   ├── stores/                       # Gerenciamento de estado global com Zustand
│   │   ├── collection.store.ts
│   │   └── ui.store.ts
│   │
│   ├── hooks/                        # Custom hooks globais
│   │   ├── useCollection.ts
│   │   ├── useProgress.ts
│   │   ├── useSlugAvailability.ts
│   │   ├── useClipboard.ts
│   │   └── useOptimisticSync.ts
│   │
│   ├── lib/                          # Utilitários compartilhados (funções puras)
│   │   ├── slug.ts
│   │   ├── format.ts
│   │   └── cn.ts                     # Assistente de classes Tailwind (clsx + tailwind-merge)
│   │
│   ├── types/                        # Definições centrais de tipos de entrada/saída
│   │   └── index.ts
│   │
│   └── middleware.ts                 # Middleware global do Next.js (autenticação de rotas)
│
├── public/                           # Arquivos estáticos
│   └── icons/                        # Ícones estáticos e SVGs
│
├── supabase/                         # Configuração e banco de dados local do Supabase
│   ├── migrations/                   # Arquivos SQL de migração incremental e versionada
│   │   ├── 001_create_tables.sql
│   │   ├── 002_rls_policies.sql
│   │   ├── 003_triggers.sql
│   │   └── 004_indexes.sql
│   └── seed/                         # Carga inicial de dados
│       ├── stickers.csv              # Listagem base de figurinhas (~700 cromos)
│       └── seed.sql                  # Script SQL gerador de seed
│
├── .env.local                        # Chaves e segredos de ambiente local (Não comitar!)
├── .env.example                      # Template de variáveis de ambiente obrigatórias
├── next.config.js                    # Configurações do Next.js
├── tailwind.config.ts                # Configuração do Tailwind CSS
├── tsconfig.json                     # Configurações do compilador TypeScript
└── package.json                      # Scripts e dependências do projeto
```

---

## 🛠️ Regras de Importação de Camadas

Para manter o acoplamento baixo, é proibido criar dependências cíclicas ou importar de camadas erradas.
Siga a hierarquia:
```
app/ → presentation/ → stores/ → application/ → domain/
                                ↑
                         infrastructure/
                        (implementa ports)
```
- **Proibido**:
  - `domain` importar de qualquer outra pasta/camada.
  - `application` importar de `infrastructure` (use injeção de dependência via `ports`).
  - `presentation` (Componentes React) importar diretamente de repositórios.



  