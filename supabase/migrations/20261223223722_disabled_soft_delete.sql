-- ============================================================================
-- 011: BAJA LÓGICA CON EL CAMPO disabled
--
-- Regla del proyecto:
--   1. Los contenidos (questions, answers, users) nunca se eliminan físicamente.
--   2. La baja lógica se hace marcando disabled = true.
--   3. Todas las consultas, RPC y procesos de eliminación deben ignorar los
--      registros con disabled = true.
--   4. La identidad sigue saliendo de auth.uid() y los usuarios deshabilitados
--      no pueden operar en la aplicación.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Columnas disabled en contenidos y usuarios
-- ---------------------------------------------------------------------------
ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS disabled BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE public.questions
  ADD COLUMN IF NOT EXISTS disabled BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE public.answers
  ADD COLUMN IF NOT EXISTS disabled BOOLEAN NOT NULL DEFAULT false;

COMMENT ON COLUMN public.users.disabled IS 'Baja lógica del usuario: true = deshabilitado, conserva su registro e historial.';
COMMENT ON COLUMN public.questions.disabled IS 'Baja lógica de la pregunta: true = deshabilitada, conserva su registro para trazabilidad.';
COMMENT ON COLUMN public.answers.disabled IS 'Baja lógica de la respuesta: true = deshabilitada, conserva su registro para trazabilidad.';

CREATE INDEX IF NOT EXISTS idx_users_disabled ON public.users(disabled);
CREATE INDEX IF NOT EXISTS idx_questions_disabled ON public.questions(disabled);
CREATE INDEX IF NOT EXISTS idx_answers_disabled ON public.answers(disabled);

-- ---------------------------------------------------------------------------
-- 2. Identidad y autenticación: los usuarios deshabilitados no operan
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.current_app_user_id()
RETURNS BIGINT
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public
AS $$
  SELECT id FROM public.users
  WHERE auth_id = auth.uid()
    AND disabled = false;
$$;

CREATE OR REPLACE FUNCTION public.current_role_name()
RETURNS TEXT
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public
AS $$
  SELECT r.name::TEXT
  FROM public.users u
  INNER JOIN public.roles r ON r.id = u.role_id
  WHERE u.auth_id = auth.uid()
    AND u.disabled = false;
$$;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(public.current_role_name() = 'admin', false);
$$;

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
  -- Caso migración: el perfil ya existe, está activo y el correo está confirmado.
  IF NEW.email_confirmed_at IS NOT NULL THEN
    UPDATE public.users
    SET auth_id = NEW.id
    WHERE lower(email) = v_email
      AND auth_id IS NULL
      AND disabled = false;

    IF FOUND THEN
      RETURN NEW;
    END IF;
  END IF;

  -- Una cuenta deshabilitada no puede volver a registrarse con el mismo correo.
  IF EXISTS (
    SELECT 1 FROM public.users
    WHERE lower(email) = v_email
      AND disabled = true
  ) THEN
    RAISE EXCEPTION 'La cuenta está deshabilitada';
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

-- ---------------------------------------------------------------------------
-- 3. PREGUNTAS
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_question(
  p_category_id INT,
  p_frequency_id SMALLINT,
  p_question TEXT,
  p_is_anonymous BOOLEAN DEFAULT false,
  p_parent_question_id BIGINT DEFAULT NULL
)
RETURNS TABLE (
  question_id BIGINT,
  category_id INT,
  frequency_id SMALLINT,
  parent_question_id BIGINT,
  question TEXT,
  question_date TIMESTAMPTZ,
  status VARCHAR,
  is_anonymous BOOLEAN
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid       BIGINT := public.current_app_user_id();
  v_author_id BIGINT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  IF p_question IS NULL OR char_length(trim(p_question)) = 0 THEN
    RAISE EXCEPTION 'La pregunta no puede estar vacía';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.categories c WHERE c.id = p_category_id) THEN
    RAISE EXCEPTION 'La categoría no existe';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.frequencies f WHERE f.id = p_frequency_id) THEN
    RAISE EXCEPTION 'La frecuencia no existe';
  END IF;

  IF p_parent_question_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1 FROM public.questions q
       WHERE q.id = p_parent_question_id
         AND q.disabled = false
     ) THEN
    RAISE EXCEPTION 'La pregunta padre no existe';
  END IF;

  INSERT INTO public.question_authors (user_id)
  VALUES (v_uid)
  RETURNING id INTO v_author_id;

  RETURN QUERY
  INSERT INTO public.questions (
    question_author_id, category_id, frequency_id,
    parent_question_id, question, is_anonymous
  )
  VALUES (
    v_author_id, p_category_id, p_frequency_id,
    p_parent_question_id, trim(p_question), COALESCE(p_is_anonymous, false)
  )
  RETURNING
    questions.id,
    questions.category_id,
    questions.frequency_id,
    questions.parent_question_id,
    questions.question,
    questions.question_date,
    questions.status,
    questions.is_anonymous;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_questions(
  p_status VARCHAR DEFAULT NULL,
  p_category_id INT DEFAULT NULL,
  p_limit INT DEFAULT 20,
  p_offset INT DEFAULT 0
)
RETURNS TABLE (
  question_id BIGINT,
  question TEXT,
  question_date TIMESTAMPTZ,
  status VARCHAR,
  is_anonymous BOOLEAN,
  author_display_name TEXT,
  category_id INT,
  category_name VARCHAR,
  frequency_id SMALLINT,
  frequency_name VARCHAR,
  parent_question_id BIGINT,
  answers_count BIGINT,
  total_count BIGINT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_limit  INT := LEAST(GREATEST(COALESCE(p_limit, 20), 1), 100);
  v_offset INT := GREATEST(COALESCE(p_offset, 0), 0);
BEGIN
  IF public.current_app_user_id() IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  IF public.current_role_name() NOT IN ('mentor', 'admin') THEN
    RAISE EXCEPTION 'Solo usuarios con rol mentor o admin pueden ver todas las preguntas';
  END IF;

  RETURN QUERY
  SELECT
    q.id,
    q.question,
    q.question_date,
    q.status,
    q.is_anonymous,
    CASE
      WHEN q.is_anonymous THEN 'Anónimo'
      WHEN u.id IS NULL OR u.disabled THEN 'Usuario eliminado'
      ELSE COALESCE(u.name || ' ' || u.last_names, 'Usuario eliminado')
    END,
    c.id,
    c.name,
    f.id,
    f.name,
    q.parent_question_id,
    (
      SELECT count(*)
      FROM public.answers a
      WHERE a.question_id = q.id
        AND a.disabled = false
    ),
    count(*) OVER ()
  FROM public.questions q
  INNER JOIN public.categories c ON c.id = q.category_id
  INNER JOIN public.frequencies f ON f.id = q.frequency_id
  INNER JOIN public.question_authors qa ON qa.id = q.question_author_id
  LEFT JOIN public.users u ON u.id = qa.user_id
  WHERE q.disabled = false
    AND (p_status IS NULL OR q.status = p_status)
    AND (p_category_id IS NULL OR q.category_id = p_category_id)
  ORDER BY q.question_date DESC, q.id DESC
  LIMIT v_limit OFFSET v_offset;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_question(
  p_question_id BIGINT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid            BIGINT := public.current_app_user_id();
  v_author_user_id BIGINT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  SELECT qa.user_id INTO v_author_user_id
  FROM public.questions q
  INNER JOIN public.question_authors qa ON qa.id = q.question_author_id
  WHERE q.id = p_question_id
    AND q.disabled = false;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'La pregunta no existe';
  END IF;

  IF v_author_user_id IS DISTINCT FROM v_uid AND NOT public.is_admin() THEN
    RAISE EXCEPTION 'No tienes permiso para eliminar esta pregunta';
  END IF;

  -- Baja lógica de la pregunta y de sus respuestas (equivalente al CASCADE físico).
  UPDATE public.questions
  SET disabled = true
  WHERE id = p_question_id
    AND disabled = false;

  UPDATE public.answers
  SET disabled = true
  WHERE question_id = p_question_id
    AND disabled = false;

  -- Las preguntas hijas conservan su historial, igual que el SET NULL físico.
  UPDATE public.questions
  SET parent_question_id = NULL
  WHERE parent_question_id = p_question_id
    AND disabled = false;

  RETURN true;
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. RESPUESTAS
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_answer(
  p_question_id BIGINT,
  p_answer TEXT
)
RETURNS TABLE (
  answer_id BIGINT,
  question_id BIGINT,
  user_id BIGINT,
  answer TEXT,
  answer_date TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid BIGINT := public.current_app_user_id();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  IF public.current_role_name() NOT IN ('mentor', 'admin') THEN
    RAISE EXCEPTION 'Solo usuarios con rol mentor o admin pueden responder preguntas';
  END IF;

  IF p_answer IS NULL OR char_length(trim(p_answer)) = 0 THEN
    RAISE EXCEPTION 'La respuesta no puede estar vacía';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.questions q
    WHERE q.id = p_question_id
      AND q.disabled = false
  ) THEN
    RAISE EXCEPTION 'La pregunta especificada no existe';
  END IF;

  RETURN QUERY
  INSERT INTO public.answers (question_id, user_id, answer)
  VALUES (p_question_id, v_uid, trim(p_answer))
  RETURNING
    answers.id,
    answers.question_id,
    answers.user_id,
    answers.answer,
    answers.answer_date;

  UPDATE public.questions q
  SET status = 'respondida'
  WHERE q.id = p_question_id
    AND q.status <> 'archivada'
    AND q.disabled = false;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_answers_by_question(
  p_question_id BIGINT
)
RETURNS TABLE (
  answer_id BIGINT,
  question_id BIGINT,
  mentor_id BIGINT,
  mentor_name TEXT,
  answer TEXT,
  answer_date TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF public.current_app_user_id() IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  RETURN QUERY
  SELECT
    a.id,
    a.question_id,
    u.id,
    CASE
      WHEN u.disabled THEN 'Usuario eliminado'
      ELSE (u.name || ' ' || u.last_names)::TEXT
    END,
    a.answer,
    a.answer_date
  FROM public.answers a
  INNER JOIN public.questions q ON q.id = a.question_id
  INNER JOIN public.users u ON u.id = a.user_id
  WHERE a.question_id = p_question_id
    AND a.disabled = false
    AND q.disabled = false
  ORDER BY a.answer_date ASC;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_answer(
  p_answer_id BIGINT,
  p_answer TEXT
)
RETURNS TABLE (
  answer_id BIGINT,
  question_id BIGINT,
  user_id BIGINT,
  answer TEXT,
  answer_date TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid      BIGINT := public.current_app_user_id();
  v_owner_id BIGINT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  IF p_answer IS NULL OR char_length(trim(p_answer)) = 0 THEN
    RAISE EXCEPTION 'La respuesta no puede estar vacía';
  END IF;

  SELECT a.user_id INTO v_owner_id
  FROM public.answers a
  INNER JOIN public.questions q ON q.id = a.question_id
  WHERE a.id = p_answer_id
    AND a.disabled = false
    AND q.disabled = false;

  IF v_owner_id IS NULL THEN
    RAISE EXCEPTION 'La respuesta no existe';
  END IF;

  IF v_owner_id <> v_uid AND NOT public.is_admin() THEN
    RAISE EXCEPTION 'No tienes permiso para editar esta respuesta';
  END IF;

  RETURN QUERY
  UPDATE public.answers
  SET answer = trim(p_answer),
      answer_date = now()
  WHERE answers.id = p_answer_id
    AND answers.disabled = false
  RETURNING
    answers.id,
    answers.question_id,
    answers.user_id,
    answers.answer,
    answers.answer_date;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_answer(
  p_answer_id BIGINT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid         BIGINT := public.current_app_user_id();
  v_owner_id    BIGINT;
  v_question_id BIGINT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  SELECT a.user_id, a.question_id INTO v_owner_id, v_question_id
  FROM public.answers a
  WHERE a.id = p_answer_id
    AND a.disabled = false;

  IF v_owner_id IS NULL THEN
    RAISE EXCEPTION 'La respuesta no existe';
  END IF;

  IF v_owner_id <> v_uid AND NOT public.is_admin() THEN
    RAISE EXCEPTION 'No tienes permiso para eliminar esta respuesta';
  END IF;

  -- Baja lógica: la respuesta se conserva para trazabilidad.
  UPDATE public.answers
  SET disabled = true
  WHERE id = p_answer_id
    AND disabled = false;

  IF NOT EXISTS (
    SELECT 1 FROM public.answers a
    WHERE a.question_id = v_question_id
      AND a.disabled = false
  ) THEN
    UPDATE public.questions q
    SET status = 'pendiente'
    WHERE q.id = v_question_id
      AND q.status = 'respondida'
      AND q.disabled = false;
  END IF;

  RETURN true;
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. PREGUNTAS DEL USUARIO LOGUEADO (PAGINADA)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_my_questions(
  p_status VARCHAR DEFAULT NULL,
  p_category_id INT DEFAULT NULL,
  p_limit INT DEFAULT 20,
  p_offset INT DEFAULT 0
)
RETURNS TABLE (
  question_id BIGINT,
  question TEXT,
  question_date TIMESTAMPTZ,
  status VARCHAR,
  is_anonymous BOOLEAN,
  category_id INT,
  category_name VARCHAR,
  frequency_id SMALLINT,
  frequency_name VARCHAR,
  parent_question_id BIGINT,
  answers_count BIGINT,
  total_count BIGINT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid    BIGINT := public.current_app_user_id();
  v_limit  INT := LEAST(GREATEST(COALESCE(p_limit, 20), 1), 100);
  v_offset INT := GREATEST(COALESCE(p_offset, 0), 0);
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  RETURN QUERY
  SELECT
    q.id,
    q.question,
    q.question_date,
    q.status,
    q.is_anonymous,
    c.id,
    c.name,
    f.id,
    f.name,
    q.parent_question_id,
    (
      SELECT count(*)
      FROM public.answers a
      WHERE a.question_id = q.id
        AND a.disabled = false
    ),
    count(*) OVER ()
  FROM public.questions q
  INNER JOIN public.question_authors qa ON qa.id = q.question_author_id
  INNER JOIN public.categories c ON c.id = q.category_id
  INNER JOIN public.frequencies f ON f.id = q.frequency_id
  WHERE qa.user_id = v_uid
    AND q.disabled = false
    AND (p_status IS NULL OR q.status = p_status)
    AND (p_category_id IS NULL OR q.category_id = p_category_id)
  ORDER BY q.question_date DESC, q.id DESC
  LIMIT v_limit OFFSET v_offset;
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. PERFIL DEL USUARIO LOGUEADO
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_my_profile()
RETURNS TABLE (
  user_id BIGINT,
  name VARCHAR,
  last_names VARCHAR,
  email VARCHAR,
  role_name VARCHAR,
  family_group_id INT,
  family_group_name VARCHAR
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT
    u.id,
    u.name,
    u.last_names,
    u.email,
    r.name,
    u.family_group_id,
    fg.name
  FROM public.users u
  INNER JOIN public.roles r ON r.id = u.role_id
  LEFT JOIN public.family_groups fg ON fg.id = u.family_group_id
  WHERE u.auth_id = auth.uid()
    AND u.disabled = false
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perfil no encontrado';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_my_profile(
  p_name TEXT,
  p_last_names TEXT
)
RETURNS TABLE (
  user_id BIGINT,
  name VARCHAR,
  last_names VARCHAR,
  email VARCHAR,
  role_name VARCHAR
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid BIGINT := public.current_app_user_id();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'No autenticado';
  END IF;

  IF p_name IS NULL OR char_length(trim(p_name)) = 0 THEN
    RAISE EXCEPTION 'El nombre no puede estar vacío';
  END IF;

  UPDATE public.users u
  SET name = trim(p_name),
      last_names = COALESCE(trim(p_last_names), '')
  WHERE u.id = v_uid
    AND u.disabled = false;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perfil no encontrado';
  END IF;

  RETURN QUERY
  SELECT
    u.id,
    u.name,
    u.last_names,
    u.email,
    r.name
  FROM public.users u
  INNER JOIN public.roles r ON r.id = u.role_id
  WHERE u.id = v_uid
    AND u.disabled = false
  LIMIT 1;
END;
$$;

-- ---------------------------------------------------------------------------
-- 7. ADMINISTRACIÓN DE USUARIOS
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_set_user_role(
  p_target_user_id BIGINT,
  p_role_name VARCHAR
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role_id      SMALLINT;
  v_current_role TEXT;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;

  SELECT r.id INTO v_role_id
  FROM public.roles r
  WHERE r.name = lower(trim(p_role_name));

  IF v_role_id IS NULL THEN
    RAISE EXCEPTION 'El rol especificado no es válido';
  END IF;

  SELECT r.name::TEXT INTO v_current_role
  FROM public.users u
  INNER JOIN public.roles r ON r.id = u.role_id
  WHERE u.id = p_target_user_id
    AND u.disabled = false;

  IF v_current_role IS NULL THEN
    RAISE EXCEPTION 'El usuario no existe';
  END IF;

  -- Evitar quedarse sin administradores activos.
  IF v_current_role = 'admin'
     AND lower(trim(p_role_name)) <> 'admin'
     AND (
       SELECT count(*)
       FROM public.users u2
       INNER JOIN public.roles r2 ON r2.id = u2.role_id
       WHERE r2.name = 'admin'
         AND u2.disabled = false
     ) <= 1 THEN
    RAISE EXCEPTION 'No puedes quitar el rol al último administrador';
  END IF;

  UPDATE public.users u
  SET role_id = v_role_id
  WHERE u.id = p_target_user_id
    AND u.disabled = false;

  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_delete_user(
  p_target_user_id BIGINT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_admin_id     BIGINT := public.current_app_user_id();
  v_current_role TEXT;
BEGIN
  IF v_admin_id IS NULL OR NOT public.is_admin() THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;

  IF p_target_user_id = v_admin_id THEN
    RAISE EXCEPTION 'No puedes deshabilitar tu propia cuenta';
  END IF;

  SELECT r.name::TEXT INTO v_current_role
  FROM public.users u
  INNER JOIN public.roles r ON r.id = u.role_id
  WHERE u.id = p_target_user_id
    AND u.disabled = false;

  IF v_current_role IS NULL THEN
    RAISE EXCEPTION 'El usuario no existe';
  END IF;

  IF v_current_role = 'admin'
     AND (
       SELECT count(*)
       FROM public.users u2
       INNER JOIN public.roles r2 ON r2.id = u2.role_id
       WHERE r2.name = 'admin'
         AND u2.disabled = false
     ) <= 1 THEN
    RAISE EXCEPTION 'No puedes deshabilitar al último administrador';
  END IF;

  -- Baja lógica: se conserva el usuario para trazabilidad.
  UPDATE public.users
  SET disabled = true
  WHERE id = p_target_user_id
    AND disabled = false;

  RETURN true;
END;
$$;

-- ---------------------------------------------------------------------------
-- 8. RLS: el perfil propio deshabilitado tampoco es visible por API directa
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "own profile" ON public.users;
CREATE POLICY "own profile" ON public.users
  FOR SELECT TO authenticated
  USING (auth_id = auth.uid() AND disabled = false);

-- ---------------------------------------------------------------------------
-- 9. Permisos de las funciones nuevas
-- ---------------------------------------------------------------------------
REVOKE EXECUTE ON FUNCTION public.delete_question(BIGINT)   FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.delete_question(BIGINT)   TO authenticated;

REVOKE EXECUTE ON FUNCTION public.admin_delete_user(BIGINT) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.admin_delete_user(BIGINT) TO authenticated;

NOTIFY pgrst, 'reload schema';
