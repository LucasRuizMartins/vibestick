# Skill: Banco de Dados, Repositórios e Supabase (Infrastructure Layer)

Esta diretriz detalha as regras e padrões para o desenvolvimento em `supabase/` (banco de dados, triggers, seeds e segurança RLS) e `src/infrastructure/` (implementações de repositórios e conexões com provedores externos).

---

## 🎯 Princípios e Restrições
1. **Segurança Garantida no Banco (RLS):** O frontend pode ocultar botões, mas a barreira de segurança definitiva deve residir nas Row-Level Security (RLS) policies no PostgreSQL. É proibido permitir mutações que não correspondam à identidade autenticada (`auth.uid()`).
2. **Camada de Adaptação (Repositórios):** Repositórios em `src/infrastructure/repositories/` devem traduzir os dados que vêm do banco (formatos de tabelas SQL, colunas snake_case) para entidades puras de domínio (camelCase).
3. **Migrações Incrementais e SQL Puro:** Qualquer alteração no banco de dados deve ser declarada como uma nova migração incremental em `supabase/migrations/` no formato `XXX_nome_migracao.sql`.

---

## 📁 Detalhamento e Padrões de Código

### 1. Row-Level Security (RLS) e Triggers
Exemplo prático de segurança de isolamento e trigger automatizado no banco de dados:

```sql
-- supabase/migrations/002_rls_policies.sql

-- Habilitar RLS nas tabelas mutáveis
ALTER TABLE user_stickers ENABLE ROW LEVEL SECURITY;
ALTER TABLE users ENABLE ROW LEVEL SECURITY;

-- Política 1: Apenas o próprio usuário autenticado pode escrever (inserir, atualizar, apagar) na sua coleção
CREATE POLICY "owner_write_policy" ON user_stickers
  FOR ALL
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- Política 2: Qualquer pessoa (anônima ou autenticada) pode ler a coleção de figurinhas de um usuário
-- útil para renderizar os álbuns públicos e listas de troca
CREATE POLICY "public_read_policy" ON user_stickers
  FOR SELECT
  TO public
  USING (true);
```

```sql
-- supabase/migrations/003_triggers.sql
-- Trigger para atualizar automaticamente o campo updated_at de registros modificados
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_user_stickers_updated_at
  BEFORE UPDATE ON user_stickers
  FOR EACH ROW
  EXECUTE FUNCTION set_updated_at();
```

### 2. Implementação do Repositório (Adapter)
O repositório concreto recebe o cliente Supabase e implementa a interface (port) da camada de aplicação, fazendo a tradução das propriedades.

```typescript
// src/infrastructure/repositories/supabase-collection.repository.ts
import { SupabaseClient } from '@supabase/supabase-js';
import { ICollectionRepository } from '@/application/ports/collection.repository';
import { UserSticker } from '@/domain/entities/user-sticker';

export class SupabaseCollectionRepository implements ICollectionRepository {
  constructor(private readonly supabase: SupabaseClient) {}

  public async findByIds(userId: string, stickerId: number): Promise<UserSticker | null> {
    const { data, error } = await this.supabase
      .from('user_stickers')
      .select('*')
      .eq('user_id', userId)
      .eq('sticker_id', stickerId)
      .maybeSingle();

    if (error) {
      throw new Error(`Erro ao buscar figurinha: ${error.message}`);
    }

    if (!data) return null;

    // Tradução de SQL (snake_case) para Entidade de Domínio (camelCase)
    return {
      id: data.id,
      userId: data.user_id,
      stickerId: data.sticker_id,
      owned: data.owned,
      quantityOwned: data.quantity_owned,
      quantityForTrade: data.quantity_for_trade,
      updatedAt: data.updated_at,
    };
  }

  public async save(userSticker: UserSticker): Promise<UserSticker> {
    const { data, error } = await this.supabase
      .from('user_stickers')
      .upsert({
        user_id: userSticker.userId,
        sticker_id: userSticker.stickerId,
        owned: userSticker.owned,
        quantity_owned: userSticker.quantityOwned,
        quantity_for_trade: userSticker.quantityForTrade,
      }, {
        onConflict: 'user_id,sticker_id'
      })
      .select()
      .single();

    if (error) {
      throw new Error(`Erro ao salvar figurinha no banco: ${error.message}`);
    }

    return {
      id: data.id,
      userId: data.user_id,
      stickerId: data.sticker_id,
      owned: data.owned,
      quantityOwned: data.quantity_owned,
      quantityForTrade: data.quantity_for_trade,
      updatedAt: data.updated_at,
    };
  }

  public async saveBulk(userStickers: UserSticker[]): Promise<UserSticker[]> {
    // Implementação de inserção bulk no banco...
    throw new Error("Método não implementado.");
  }

  public async getProgressStats(userId: string): Promise<{ selectionId: number; ownedCount: number; totalCount: number }[]> {
    // Queries complexas ou views customizadas podem ser acessadas aqui
    throw new Error("Método não implementado.");
  }
}
```

---

## 🚦 Checklist de Code Review para Banco e Repositórios
- [ ] Novas tabelas ou colunas foram adicionadas sem arquivo de migração incremental correspondente em `supabase/migrations/`? *(Se sim, rejeitar).*
- [ ] As tabelas que guardam dados dos usuários possuem políticas RLS habilitadas (`ENABLE ROW LEVEL SECURITY`)? *(Sempre obrigatório).*
- [ ] O repositório está exportando o objeto de erro do Supabase ou tipos gerados pelo banco diretamente para fora? *(Não. Deve converter erros para exceções amigáveis do sistema e expor apenas as Entidades de Domínio).*
- [ ] As chaves compostas necessárias (ex: `UNIQUE (user_id, sticker_id)`) estão configuradas para evitar registros duplicados em relacionamentos N:N?
