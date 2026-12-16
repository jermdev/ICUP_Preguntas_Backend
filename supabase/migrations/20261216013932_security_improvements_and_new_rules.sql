-- ============================================================================
-- 001: BASE PARA SUPABASE AUTH
-- No rompe nada existente. Puede ejecutarse con la app actual funcionando.
-- ============================================================================

-- 1. Vincular el perfil (public.users) con auth.users
ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS auth_id UUID UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE;

-- 2. La contraseña ya no vive en public.users (la gestiona Supabase Auth).
--    Se vuelve opcional para que el trigger pueda crear perfiles sin ella.
ALTER TABLE public.users ALTER COLUMN password DROP NOT NULL;

-- 3. Correo único e insensible a mayúsculas (si falla, hay duplicados que limpiar)
CREATE UNIQUE INDEX IF NOT EXISTS users_email_lower_uidx
  ON public.users (lower(email));

-- 4. Funciones auxiliares de identidad (la identidad sale del JWT)
CREATE OR REPLACE FUNCTION public.current_app_user_id()
RETURNS BIGINT
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public
AS $$
  SELECT id FROM public.users WHERE auth_id = auth.uid();
$$;

CREATE OR REPLACE FUNCTION public.current_role_name()
RETURNS TEXT
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public
AS $$
  SELECT r.name::TEXT
  FROM public.users u
  JOIN public.roles r ON r.id = u.role_id
  WHERE u.auth_id = auth.uid();
$$;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(public.current_role_name() = 'admin', false);
$$;

-- 5. Trigger: cada alta en auth.users crea su perfil SIEMPRE como 'consultant'.
--    El rol NUNCA se lee de raw_user_meta_data (lo controla el cliente).
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role_id SMALLINT;
  v_email   TEXT := lower(trim(NEW.email));
BEGIN
  -- Caso migración: el perfil ya existe y el correo está confirmado -> solo se vincula.
  -- (Se exige correo confirmado para evitar que alguien secuestre un perfil
  --  legado registrándose con un correo ajeno sin verificarlo.)
  IF NEW.email_confirmed_at IS NOT NULL THEN
    UPDATE public.users
    SET auth_id = NEW.id
    WHERE lower(email) = v_email AND auth_id IS NULL;

    IF FOUND THEN
      RETURN NEW;
    END IF;
  END IF;

  SELECT id INTO v_role_id FROM public.roles WHERE name = 'consultant';
  IF v_role_id IS NULL THEN
    RAISE EXCEPTION 'No existe el rol consultant';
  END IF;

  INSERT INTO public.users (auth_id, role_id, name, last_names, email)
  VALUES (
    NEW.id,
    v_role_id,
    COALESCE(NULLIF(trim(NEW.raw_user_meta_data ->> 'name'), ''), split_part(v_email, '@', 1)),
    COALESCE(trim(NEW.raw_user_meta_data ->> 'last_names'), ''),
    v_email
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();