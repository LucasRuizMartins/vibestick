# Skill: Casos de Uso e Inversão de Dependências (Application Layer)

Esta diretriz define as regras de desenvolvimento para a camada `src/application/` do Álbum de Figurinhas. Ela atua como mediadora, orquestrando as entidades de domínio e as interfaces de infraestrutura sem se acoplar a implementações tecnológicas específicas.

---

## 🎯 Princípios e Restrições
1. **Dependency Inversion (DIP):** A camada de aplicação define os contratos (interfaces) de que necessita para funcionar na subpasta `ports/`. Ela nunca sabe quem ou como esses contratos são implementados.
2. **Isolamento de Infraestrutura:** É expressamente proibido importar qualquer arquivo da pasta `@/infrastructure/` (ex: clientes Supabase, middlewares, bibliotecas HTTP).
3. **Orquestração de Lógica:** Casos de uso (`use-cases/`) não tomam decisões de regras de negócio fundamentais sozinhos. Eles recuperam os dados via `ports`, passam os dados para as entidades e regras de `domain/` processarem, e persistem o resultado de volta através das `ports`.

---

## 📁 Estrutura Detalhada e Exemplos

### 1. Portas / Interfaces (`src/application/ports/`)
Contratos abstratos que a camada de infraestrutura deve obrigatoriamente implementar.

```typescript
// src/application/ports/collection.repository.ts
import { UserSticker } from '@/domain/entities/user-sticker';

export interface ICollectionRepository {
  findByUser(userId: string): Promise<UserSticker[]>;
  findByIds(userId: string, stickerId: number): Promise<UserSticker | null>;
  save(userSticker: UserSticker): Promise<UserSticker>;
  saveBulk(userStickers: UserSticker[]): Promise<UserSticker[]>;
  getProgressStats(userId: string): Promise<{ selectionId: number; ownedCount: number; totalCount: number }[]>;
}
```

### 2. Casos de Uso (`src/application/use-cases/`)
Orquestradores de fluxo. Executam uma ação de negócio específica do sistema.

```typescript
// src/application/use-cases/collection/update-quantity.ts
import { ICollectionRepository } from '../../ports/collection.repository';
import { canMarkForTrade } from '@/domain/rules/trade-eligibility';
import { UserSticker } from '@/domain/entities/user-sticker';

export interface UpdateQuantityDTO {
  userId: string;
  stickerId: number;
  quantityOwned: number;
}

export class UpdateQuantityUseCase {
  constructor(private readonly collectionRepo: ICollectionRepository) {}

  public async execute(dto: UpdateQuantityDTO): Promise<UserSticker> {
    if (dto.quantityOwned < 0) {
      throw new Error("A quantidade de figurinhas possuídas não pode ser negativa.");
    }

    // 1. Recuperar o registro atual ou inicializar um novo
    let userSticker = await this.collectionRepo.findByIds(dto.userId, dto.stickerId);

    const isOwned = dto.quantityOwned > 0;

    if (!userSticker) {
      userSticker = {
        id: "", // Gerado pela infraestrutura/banco
        userId: dto.userId,
        stickerId: dto.stickerId,
        owned: isOwned,
        quantityOwned: dto.quantityOwned,
        quantityForTrade: 0,
        updatedAt: new Date().toISOString(),
      };
    } else {
      userSticker.owned = isOwned;
      userSticker.quantityOwned = dto.quantityOwned;

      // Regra de Domínio: Ajustar quantidade para troca caso viole a elegibilidade
      if (!canMarkForTrade(userSticker.quantityOwned, userSticker.quantityForTrade, userSticker.owned)) {
        // Reduz a quantidade para troca ao máximo permitido (quantidade_possuída - 1) se possuir repetida, ou zero
        userSticker.quantityForTrade = isOwned && userSticker.quantityOwned > 1 
          ? userSticker.quantityOwned - 1 
          : 0;
      }
    }

    // 2. Persistir alterações
    return await this.collectionRepo.save(userSticker);
  }
}
```

---

## 🚦 Injeção de Dependência na Prática (Exemplo da Camada `app`)
Para utilizar o caso de uso nas API Routes, a injeção é resolvida passando a implementação concreta da infraestrutura para o construtor do caso de uso:

```typescript
// Exemplo em src/app/api/my-collection/[sticker_id]/route.ts (Camada app)
import { SupabaseCollectionRepository } from '@/infrastructure/repositories/supabase-collection.repository';
import { UpdateQuantityUseCase } from '@/application/use-cases/collection/update-quantity';
import { createServerClient } from '@/infrastructure/supabase/server';

export async function PATCH(request: Request, { params }: { params: { sticker_id: string } }) {
  const supabase = createServerClient();
  
  // Repositório concreto (Adapter) é instanciado
  const collectionRepo = new SupabaseCollectionRepository(supabase);
  
  // Caso de uso (UseCase) recebe o repositório concreto via injeção pela interface ICollectionRepository
  const updateQuantityUseCase = new UpdateQuantityUseCase(collectionRepo);

  // Execução
  // const result = await updateQuantityUseCase.execute({...});
}
```

---

## 🚦 Checklist de Code Review para Casos de Uso
- [ ] O arquivo importa `@supabase/supabase-js`, `fetch` ou outro cliente de API? *(Se sim, mover essa lógica para um repositório em `infrastructure/` e acessar via `port`).*
- [ ] O caso de uso implementa regras de negócio diretamente ao invés de delegar a `domain/rules/`? *(Se sim, extrair lógica duplicada de regras).*
- [ ] As assinaturas de métodos nas `ports/` expõem detalhes técnicos (como tipos do Supabase ou classes HTTP)? *(Devem expor apenas tipos puros de `domain/entities/`).*
