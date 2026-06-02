# Matriz de Competências (Skills Matrix) — Álbum de Figurinhas

Este documento mapeia as competências técnicas e de engenharia necessárias para implementar com sucesso o Álbum de Figurinhas Virtual da Copa do Mundo, divididas pelas camadas da **Clean Architecture** e pelos requisitos não-funcionais do projeto.

---

## 🗺️ Matriz de Perfis e Habilidades

| Perfil / Função | Camada de Atuação | Responsabilidade Principal | Habilidades Técnicas Chave | Regra de Ouro da Arquitetura |
| :--- | :--- | :--- | :--- | :--- |
| **Domain Engineer** | `src/domain/` | Criar a lógica de negócio central e garantir que as regras fundamentais estejam isoladas. | TypeScript Avançado, DDD (Value Objects), Funções Purificadas. | **Zero dependências externas.** Nenhuma biblioteca, framework ou outra camada pode ser importada. |
| **Application Architect** | `src/application/` | Definir interfaces (`ports`) de I/O e orquestrar fluxos nos casos de uso (`use-cases`). | Design de Interfaces, Inversão de Dependência, Padrão Command/Orchestrator. | **Independência de tecnologia.** Nunca instanciar ou importar clientes de banco, APIs ou bibliotecas de I/O. |
| **Supabase & DB Specialist** | `src/infrastructure/` | Desenvolver o banco PostgreSQL, migrações, scripts de seed e as políticas de segurança RLS. | PL/pgSQL, Modelagem Relacional, Row-Level Security, Performance SQL. | **Segurança no Banco.** Toda validação de acesso e mutação deve ser garantida no banco via RLS. |
| **API & Backend Developer** | `src/app/api/` e `src/app/u/` | Implementar endpoints HTTP, lidar com autenticação e renderização de rotas SSR com SEO. | Next.js App Router, Zod Validation, SSR, Open Graph, Web Performance. | **Delegadores Puros.** Rotas e APIs apenas validam entrada HTTP, chamam o caso de uso e retornam o payload. |
| **Frontend/UX Engineer** | `src/presentation/` e `src/stores/` | Construir componentes React interativos, gerenciar estado com Zustand e polir a UX. | Tailwind/Vanilla CSS, CSS Grid Avançado, Zustand, Optimistic UI Updates, Mobile-first. | **Co-location e Estados Fluídos.** Estilos e lógicas específicas ficam junto da feature. A UI nunca deve travar em requisições. |

---

## 🛠️ Detalhamento das Competências Técnicas

### 1. Modelagem e Engenharia de Domínio (`domain/`)
- **Value Objects:** Capacidade de criar tipos que se autovalidam na inicialização (ex: garantir que `public-slug` não tenha caracteres especiais e que a quantidade para troca não exceda o limite).
- **Domain Rules:** Desenvolvimento de regras puras e testáveis sem mockar bancos ou data/hora (ex: calcular progresso da coleção recebendo arrays puros).

### 2. Padrões de Inversão de Dependência (`application/`)
- **Port-Adapter Pattern:** Saber definir contratos de repositórios (ex: `IUserRepository`) na camada de aplicação que serão implementados externamente na infraestrutura.
- **Orquestração de Casos de Uso:** Capacidade de encadear chamadas a repositórios e regras de domínio mantendo o código agnóstico a se os dados vêm do Supabase, LocalStorage ou de um mock de testes.

### 3. PostgreSQL, Segurança e Supabase (`infrastructure/`)
- **Políticas RLS do Supabase:** Habilidade crítica de desenhar políticas complexas onde usuários autenticados escrevem apenas em suas próprias linhas (`auth.uid() = user_id`), mas qualquer usuário anônimo pode ler as figurinhas baseando-se no slug público do perfil.
- **Seed de Alta Fidelidade:** Scripting (Python/SQL) para povoar dados estáticos de seleções e figurinhas garantindo que as posições físicas do álbum real estejam representadas no banco de forma confiável.

### 4. Engenharia de API e Roteamento Next.js (`app/`)
- **SSR (Server-Side Rendering) Eficiente:** Buscar dados diretamente no banco de dados através do cliente do Supabase para requisição no servidor para alimentar meta tags de SEO de forma instantânea.
- **Segurança de Endpoints:** Proteção usando middlewares de autenticação e validação estrita com Zod em rotas mutáveis (PATCH).

### 5. Desenvolvimento de UI Responsiva e Estado Fluído (`presentation/`)
- **CSS Grid de Alta Fidelidade:** Grid responsivo que imita perfeitamente as páginas do álbum físico baseando-se no `album_page` e `album_position`.
- **Optimistic Updates com Zustand:** Atualizar a interface do usuário instantaneamente e sincronizar com o banco em segundo plano, contendo lógica para reverter a ação do usuário no estado local e disparar toasts em caso de falha de conexão.
- **Mobile-first Design:** Garantir targets de clique apropriados para dedos humanos em badges de quantidade e navegação horizontal fluída em dispositivos móveis.

---

## 📈 Critérios de Avaliação de Código (Quality Gates)

Antes de aprovar qualquer alteração ou merge no projeto, o código deve ser validado contra os seguintes critérios:
1. **Regras de Importação:** Verificação se arquivos na pasta `src/domain/` ou `src/application/` possuem imports contendo `@/infrastructure/` ou `@/app/` (deve falhar imediatamente).
2. **Duplicação de Regras:** Garantir que cálculos de progresso ou elegibilidade de trocas não estejam duplicados no frontend (React) e na API Route. Devem ser importados de `domain/rules/`.
3. **UX Mobile:** Todos os novos componentes interativos devem ser testados e responsivos em telas de pelo menos `375px`.
