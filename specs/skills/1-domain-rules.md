# Skill: Regras de Domínio e Tipagem Pura (Domain Layer)

Esta diretriz define as regras de desenvolvimento para a camada `src/domain/` do Álbum de Figurinhas. Essa camada representa o núcleo lógico do sistema e deve conter apenas código TypeScript puro, livre de dependências externas.

---

## 🎯 Princípios e Restrições
1. **Isolamento Total (Zero Dependencies):** É proibido importar qualquer pacote externo do `package.json`, exceto utilitários de tipagem nativos do TypeScript ou bibliotecas de tipos puros se absolutamente necessário (ex: tipos utilitários).
2. **Sem Conceitos de Entrada e Saída (I/O):** A camada de domínio não deve ter conhecimento de bancos de dados (Supabase, SQL), requisições HTTP (Next.js, fetch), sessões de usuário ou renderização visual (React).
3. **Imutabilidade e Pureza:** Dados devem ser tratados como imutáveis quando possível. Regras de negócio devem ser modeladas como funções puras (mesma entrada sempre gera a mesma saída, sem efeitos colaterais).

---

## 📁 Estrutura Detalhada e Exemplos

### 1. Entidades (`src/domain/entities/`)
Definem as interfaces e estruturas de dados centrais do negócio.

```typescript
// src/domain/entities/sticker.ts
export type Position = 'Goleiro' | 'Defensor' | 'Meio-campista' | 'Atacante';

export interface Sticker {
  id: number;
  selectionId: number;
  code: string;           // Ex: "BRA-1"
  playerName: string;
  position: Position;
  albumPage: number;
  albumPosition: number;  // Posição na grade (1 a 20)
}

// src/domain/entities/user-sticker.ts
export interface UserSticker {
  id: string;
  userId: string;
  stickerId: number;
  owned: boolean;
  quantityOwned: number;
  quantityForTrade: number;
  updatedAt: string;      // ISO string
}
```

### 2. Objetos de Valor (`src/domain/value-objects/`)
Estruturas que contêm lógica de validação acoplada à criação dos dados, garantindo que nenhum dado inconsistente navegue pelas camadas internas.

```typescript
// src/domain/value-objects/public-slug.ts
export class PublicSlug {
  private readonly value: string;

  private constructor(value: string) {
    this.value = value;
  }

  public static create(username: string): PublicSlug {
    const sanitized = username
      .toLowerCase()
      .normalize("NFD")
      .replace(/[\u0300-\u036f]/g, "") // Remove acentos
      .replace(/[^a-z0-9-]/g, "-")      // Substitui caracteres especiais por '-'
      .replace(/-+/g, "-")              // Evita múltiplos '-' seguidos
      .replace(/^-|-$/g, "");           // Remove '-' no início/fim

    if (sanitized.length < 3) {
      throw new Error("O slug público deve ter no mínimo 3 caracteres válidos.");
    }
    return new PublicSlug(sanitized);
  }

  public getValue(): string {
    return this.value;
  }
}
```

### 3. Regras de Negócio Funcionais (`src/domain/rules/`)
Funções puras que operam sobre as entidades para responder a perguntas de negócio.

```typescript
// src/domain/rules/trade-eligibility.ts
/**
 * Valida se um usuário pode disponibilizar determinada quantidade de figurinhas para troca
 * com base no total de figurinhas que ele possui.
 * Regra: Só é possível trocar figurinhas repetidas (owned = true e quantityOwned > 1).
 * A quantidade máxima para troca é (quantityOwned - 1).
 */
export function canMarkForTrade(quantityOwned: number, quantityForTrade: number, owned: boolean): boolean {
  if (!owned || quantityOwned <= 1) {
    return false;
  }
  return quantityForTrade >= 0 && quantityForTrade <= (quantityOwned - 1);
}

// src/domain/rules/sticker-state.ts
export type StickerState = 'missing' | 'owned' | 'repeated';

export function getStickerState(userSticker?: { owned: boolean; quantityOwned: number }): StickerState {
  if (!userSticker || !userSticker.owned || userSticker.quantityOwned === 0) {
    return 'missing';
  }
  return userSticker.quantityOwned > 1 ? 'repeated' : 'owned';
}
```

---

## 🚦 Checklist de Code Review para Domínio
- [ ] O arquivo contém imports de `@/infrastructure`, `@/application`, `@/presentation` ou `@/app`? *(Se sim, rejeitar).*
- [ ] A lógica de validação utiliza try/catch de banco de dados ou chamadas assíncronas (async/await)? *(Se sim, extrair o I/O para a camada de aplicação/infraestrutura).*
- [ ] Os value objects garantem a validade de suas propriedades no construtor ou factory?
