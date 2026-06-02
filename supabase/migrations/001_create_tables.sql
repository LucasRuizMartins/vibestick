-- 1. Tabela: Selections
CREATE TABLE selections (
  id          SERIAL PRIMARY KEY,
  name        TEXT NOT NULL,
  flag_emoji  TEXT NOT NULL,
  sort_order  INT  NOT NULL
);

-- 2. Tabela: Stickers
CREATE TABLE stickers (
  id             SERIAL PRIMARY KEY,
  selection_id   INT  NOT NULL REFERENCES selections(id) ON DELETE CASCADE,
  code           TEXT NOT NULL UNIQUE,
  player_name    TEXT NOT NULL,
  position       TEXT NOT NULL,
  album_page     INT  NOT NULL,
  album_position INT  NOT NULL
);

-- 3. Tabela: Users (Extende a auth.users interna do Supabase)
CREATE TABLE users (
  id           UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email        TEXT NOT NULL UNIQUE,
  username     TEXT NOT NULL UNIQUE,
  display_name TEXT NOT NULL,
  avatar_url   TEXT,
  public_slug  TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ DEFAULT now()
);

-- 4. Tabela: User Stickers (Coleção dos usuários)
CREATE TABLE user_stickers (
  id                 UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id            UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  sticker_id         INT  NOT NULL REFERENCES stickers(id) ON DELETE CASCADE,
  owned              BOOL NOT NULL DEFAULT false,
  quantity_owned     INT  NOT NULL DEFAULT 0,
  quantity_for_trade INT  NOT NULL DEFAULT 0,
  updated_at         TIMESTAMPTZ DEFAULT now(),
  UNIQUE (user_id, sticker_id)
);

-- 5. Índices de Performance
CREATE INDEX idx_user_stickers_user_id    ON user_stickers(user_id);
CREATE INDEX idx_user_stickers_sticker_id ON user_stickers(sticker_id);
CREATE INDEX idx_stickers_selection_id    ON stickers(selection_id);
CREATE INDEX idx_users_public_slug        ON users(public_slug);

-- 6. Trigger para atualizar automaticamento o campo updated_at
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_user_stickers_updated_at
  BEFORE UPDATE ON user_stickers
  FOR EACH ROW
  EXECUTE FUNCTION update_updated_at();

-- 7. Função e Trigger para inserir automaticamente o usuário criado via Auth do Supabase na tabela pública users
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
DECLARE
  base_username TEXT;
  temp_username TEXT;
  temp_slug TEXT;
  counter INT := 1;
BEGIN
  -- Extrair o username base a partir do e-mail
  base_username := split_part(NEW.email, '@', 1);
  
  -- Garantir que não haja caracteres inválidos no slug provisório
  base_username := lower(regexp_replace(base_username, '[^a-zA-Z0-9]', '', 'g'));
  
  -- Se o username ficou vazio após a limpeza, define um padrão
  IF base_username = '' THEN
    base_username := 'user';
  END IF;

  temp_username := base_username;
  temp_slug := base_username;

  -- Resolver colisão de username/slug único incrementalmente
  WHILE EXISTS (SELECT 1 FROM users WHERE username = temp_username OR public_slug = temp_slug) LOOP
    temp_username := base_username || counter;
    temp_slug := base_username || counter;
    counter := counter + 1;
  END LOOP;

  -- Inserção na tabela pública
  INSERT INTO users (id, email, username, display_name, public_slug)
  VALUES (
    NEW.id,
    NEW.email,
    temp_username,
    COALESCE(NEW.raw_user_meta_data->>'name', temp_username),
    temp_slug
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Trigger disparado após a criação em auth.users
CREATE OR REPLACE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION handle_new_user();
