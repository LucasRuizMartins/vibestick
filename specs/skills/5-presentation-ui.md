# Skill: Apresentação, Design Premium e Estado Global (Presentation Layer)

Esta diretriz define as regras estéticas e padrões de desenvolvimento para a UI em `src/presentation/` e o gerenciamento de estado em `src/stores/` e `src/hooks/`.

---

## 🎯 Princípios e Restrições
1. **Design System & Estética Premium:** Evitar cores primárias brutas. Utilizar paletas HSL coordenadas e suaves, transições de hover em micro-interações e cantos arredondados generosos.
2. **Co-location Estrito:** Componentes específicos de uma tela (ex: `StickerCard` da visualização do álbum) devem morar dentro de sua respectiva pasta em `src/presentation/features/album/`. Pastas compartilhadas (`shared/ui/`) contêm apenas primitivos de design puros (ex: `Button.tsx`).
3. **UX Fluída via Optimistic Updates:** A marcação de figurinhas deve atualizar visualmente no exato milissegundo do clique do usuário. A sincronização com a rede ocorre em segundo plano com tratamento de erros robusto.

---

## 📁 Detalhamento e Padrões de Código

### 1. Estado Global e Atualização Otimista (`src/stores/collection.store.ts`)
Padrão de gerenciamento Zustand que evita congelamento de tela durante requisições de rede.

```typescript
import { create } from 'zustand';
import { UserSticker } from '@/domain/entities/user-sticker';

interface CollectionState {
  stickers: Record<number, UserSticker>;
  isLoading: boolean;
  toggleStickerOwned: (stickerId: number) => Promise<void>;
  updateStickerQuantity: (stickerId: number, quantity: number) => Promise<void>;
}

export const useCollectionStore = create<CollectionState>((set, get) => ({
  stickers: {},
  isLoading: false,

  toggleStickerOwned: async (stickerId) => {
    const previousStickers = { ...get().stickers };
    const current = previousStickers[stickerId];

    // 1. ATUALIZAÇÃO OTIMISTA (Aplica na UI imediatamente)
    const isOwned = current ? !current.owned : true;
    const newQuantity = isOwned ? 1 : 0;
    
    set((state) => ({
      stickers: {
        ...state.stickers,
        [stickerId]: {
          ...state.stickers[stickerId],
          owned: isOwned,
          quantityOwned: newQuantity,
          quantityForTrade: 0, // Reseta troca
          updatedAt: new Date().toISOString()
        }
      }
    }));

    // 2. SINCRONIZAÇÃO EM BACKGROUND
    try {
      const response = await fetch(`/api/my-collection/${stickerId}`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ quantityOwned: newQuantity }),
      });

      if (!response.ok) {
        throw new Error('Falha ao salvar modificação.');
      }
    } catch (error) {
      // 3. ROLLBACK (Reverte ao estado anterior se a API falhar)
      set({ stickers: previousStickers });
      // Disparar toast de erro
      alert("Não foi possível salvar a alteração. Verifique sua rede.");
    }
  },

  updateStickerQuantity: async (stickerId, quantity) => {
    // Padrão análogo de optimistic update...
  }
}));
```

### 2. Design de Componente com Estados Visuais (`src/presentation/features/album/StickerCard.tsx`)
Renderiza a figurinha com micro-interações de hover e estados visuais harmônicos.

```typescript
import React from 'react';
import { Sticker } from '@/domain/entities/sticker';
import { UserSticker } from '@/domain/entities/user-sticker';
import { getStickerState } from '@/domain/rules/sticker-state';

interface StickerCardProps {
  sticker: Sticker;
  userSticker?: UserSticker;
  onToggle: (id: number) => void;
  isReadOnly?: boolean;
}

export const StickerCard: React.FC<StickerCardProps> = ({
  sticker,
  userSticker,
  onToggle,
  isReadOnly = false
}) => {
  const state = getStickerState(userSticker);
  
  // Mapeamento de estilos baseados na paleta premium HSL
  const cardStyles = {
    missing: "bg-slate-100 dark:bg-slate-800 text-slate-400 border-dashed border-slate-300 opacity-60",
    owned: "bg-white dark:bg-slate-900 border-emerald-500 text-slate-800 dark:text-slate-100 shadow-md",
    repeated: "bg-amber-50 dark:bg-amber-950/20 border-amber-500 text-slate-800 dark:text-slate-100 shadow-md ring-2 ring-amber-300/50"
  };

  return (
    <div
      onClick={() => !isReadOnly && onToggle(sticker.id)}
      className={`
        relative flex flex-col items-center justify-between p-3 rounded-xl border transition-all duration-300 
        ${cardStyles[state]} 
        ${!isReadOnly ? 'cursor-pointer hover:scale-105 active:scale-95' : 'cursor-default'}
      `}
      style={{ minHeight: '120px' }}
    >
      {/* Badge de repetidas */}
      {state === 'repeated' && userSticker && (
        <span className="absolute -top-2 -right-2 flex h-6 w-6 items-center justify-center rounded-full bg-amber-500 text-xs font-bold text-white shadow-sm animate-pulse-subtle">
          +{userSticker.quantityOwned - 1}
        </span>
      )}

      {/* ID/Código da Figurinha */}
      <span className="text-xs font-mono tracking-wider opacity-60">{sticker.code}</span>

      {/* Informações Centrais */}
      <div className="text-center my-2">
        <p className="text-sm font-semibold truncate max-w-[120px]">{sticker.playerName}</p>
        <span className="text-[10px] uppercase tracking-wider opacity-50">{sticker.position}</span>
      </div>

      {/* Indicador de Página do Álbum */}
      <span className="text-[10px] opacity-40">Pág. {sticker.albumPage}</span>
    </div>
  );
};
```

---

## 🚦 Checklist de Code Review para Apresentação
- [ ] O componente está acessando o banco de dados diretamente via Supabase client? *(Se sim, refatorar para chamar as ações da Store).*
- [ ] O grid de figurinhas está usando colunas genéricas fixas em mobile? *(Não. Deve ser flexível e mobile-first, ex: 4 colunas em mobile e até 8 colunas em desktop).*
- [ ] O clique na figurinha trava a UI em um spinner antes de registrar a alteração? *(Não. Deve atualizar otimisticamente sem delay perceptível).*
- [ ] As interações de hover nos cards ou botões carecem de transições CSS? *(Garantir transições suaves de pelo menos 150ms).*
- [ ] Os badges de `+` e `-` possuem tamanho mínimo de toque apropriado para telas de celular (touch target ≥ 44px)? *(Fundamental para a responsividade).*
