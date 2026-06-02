# Skill: Roteamento, API e SSR (Next.js App Router)

Esta diretriz orienta o desenvolvimento na pasta `src/app/` (rotas e layouts) e `src/app/api/` (rotas de API), assegurando o aproveitamento correto dos recursos do Next.js 14 (App Router) em conformidade com a Clean Architecture.

---

## 🎯 Princípios e Restrições
1. **Delegadores de Controle (No Business Logic):** Arquivos `route.ts` e `page.tsx` são controladores. Sua única responsabilidade é tratar as entradas da requisição (cookies, headers, body, query parameters), repassar aos Casos de Uso correspondentes e devolver a resposta HTTP formatada.
2. **Separação por Route Groups:**
   - **`(auth)`**: Telas públicas de acesso (Login/Cadastro). Não devem possuir verificação de sessão restrita ou layouts com cabeçalhos de usuário.
   - **`(app)`**: Telas restritas e autenticadas do sistema. O layout pai `(app)/layout.tsx` deve validar a sessão server-side antes de renderizar os filhos.
3. **SSR para SEO em Rotas Públicas:** As páginas sob `/u/[slug]` devem buscar dados no servidor para renderização HTML estática imediata, otimizando metadados Open Graph para preview em redes sociais.

---

## 📁 Detalhamento e Padrões de Código

### 1. Rota de API com Validação Zod e Injeção
Exemplo de tratamento de erros HTTP e validação estruturada em `route.ts`:

```typescript
// src/app/api/my-collection/[sticker_id]/route.ts
import { NextResponse } from 'next/server';
import { z } from 'zod';
import { createServerClient } from '@/infrastructure/supabase/server';
import { SupabaseCollectionRepository } from '@/infrastructure/repositories/supabase-collection.repository';
import { UpdateQuantityUseCase } from '@/application/use-cases/collection/update-quantity';

// Schema de Validação de Entrada
const updateStickerSchema = z.object({
  quantityOwned: z.number().int().min(0),
});

export async function PATCH(
  request: Request,
  { params }: { params: { sticker_id: string } }
) {
  try {
    const supabase = createServerClient();
    
    // 1. Validar autenticação
    const { data: { session } } = await supabase.auth.getSession();
    if (!session) {
      return NextResponse.json({ error: 'Não autorizado.' }, { status: 401 });
    }

    const stickerId = parseInt(params.sticker_id, 10);
    if (isNaN(stickerId)) {
      return NextResponse.json({ error: 'ID da figurinha inválido.' }, { status: 400 });
    }

    // 2. Validar payload com Zod
    const body = await request.json();
    const result = updateStickerSchema.safeParse(body);
    if (!result.success) {
      return NextResponse.json({ error: 'Dados de entrada inválidos.', details: result.error.format() }, { status: 400 });
    }

    // 3. Orquestração e injeção do Caso de Uso
    const repository = new SupabaseCollectionRepository(supabase);
    const useCase = new UpdateQuantityUseCase(repository);

    const updatedSticker = await useCase.execute({
      userId: session.user.id,
      stickerId,
      quantityOwned: result.data.quantityOwned,
    });

    return NextResponse.json({ sticker: updatedSticker }, { status: 200 });

  } catch (error: any) {
    console.error("Erro PATCH sticker:", error);
    return NextResponse.json({ error: error.message || 'Erro interno do servidor.' }, { status: 500 });
  }
}
```

### 2. Página Pública com SSR e Metadados Dinâmicos (Open Graph)
Para garantir indexação impecável ao compartilhar o álbum no WhatsApp:

```typescript
// src/app/u/[slug]/page.tsx
import { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { createServerClient } from '@/infrastructure/supabase/server';
import { PublicAlbumView } from '@/presentation/features/sharing/PublicAlbumView';

interface Props {
  params: { slug: string };
}

// 1. Geração de Metadados no Servidor (Executa antes da renderização)
export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const supabase = createServerClient();
  
  const { data: user } = await supabase
    .from('users')
    .select('display_name, public_slug')
    .eq('public_slug', params.slug)
    .maybeSingle();

  if (!user) return {};

  // Buscar progresso básico para o card de compartilhamento
  const { count: ownedCount } = await supabase
    .from('user_stickers')
    .select('*', { count: 'exact', head: true })
    .eq('owned', true)
    .eq('user_id', user.public_slug); // Simulado

  return {
    title: `Álbum de Figurinhas de ${user.display_name}`,
    description: `Acompanhe e troque figurinhas repetidas do álbum da copa de ${user.display_name}.`,
    openGraph: {
      title: `Álbum de Figurinhas de ${user.display_name}`,
      description: `Clique para ver quais figurinhas faltam ou estão repetidas para troca!`,
      type: 'website',
    },
  };
}

// 2. Renderização do Servidor (SSR)
export default async function PublicSharePage({ params }: Props) {
  const supabase = createServerClient();
  
  // Recuperar dados do dono do álbum
  const { data: profile } = await supabase
    .from('users')
    .select('id, display_name, avatar_url, public_slug')
    .eq('public_slug', params.slug)
    .maybeSingle();

  if (!profile) {
    notFound(); // Redireciona para not-found.tsx
  }

  // Buscar coleção para renderização inicial
  const { data: collection } = await supabase
    .from('user_stickers')
    .select('*')
    .eq('user_id', profile.id);

  return (
    <PublicAlbumView 
      profile={profile} 
      initialCollection={collection || []} 
    />
  );
}
```

---

## 🚦 Checklist de Code Review para Rotas
- [ ] Há código de acesso ao banco (ex: `.from('user_stickers')`) no arquivo da rota API PATCH/POST? *(Se sim, mover para a camada de Repositórios e injetar via UseCase).*
- [ ] A rota dinâmica `/u/[slug]` está usando `'use client'`? *(Não! Ela deve ser Server Component para executar a query no servidor e prover SEO dinâmico. Apenas componentes de folhas interativos devem ser declarados como client components).*
- [ ] Erros de requisições de API retornam códigos HTTP adequados (401 para não autenticado, 400 para erros de payload, 500 para falhas no servidor)?
