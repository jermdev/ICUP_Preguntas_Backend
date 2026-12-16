-- ============================================================================
-- 004: PERMISOS DE EJECUCIÓN Y RLS
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Permisos de funciones (en Postgres, PUBLIC puede ejecutar por defecto)
-- ---------------------------------------------------------------------------
REVOKE EXECUTE ON FUNCTION public.create_question(INT, SMALLINT, TEXT, BOOLEAN, BIGINT) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.get_questions(VARCHAR, INT)                           FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.create_answer(BIGINT, TEXT)                           FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.get_answers_by_question(BIGINT)                       FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.update_answer(BIGINT, TEXT)                           FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.delete_answer(BIGINT)                                 FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.admin_set_user_role(BIGINT, VARCHAR)                  FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_question(INT, SMALLINT, TEXT, BOOLEAN, BIGINT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_questions(VARCHAR, INT)                           TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_answer(BIGINT, TEXT)                           TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_answers_by_question(BIGINT)                       TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_answer(BIGINT, TEXT)                           TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_answer(BIGINT)                                 TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_user_role(BIGINT, VARCHAR)                  TO authenticated;

-- Helpers: útiles para el usuario autenticado, nunca para anon
REVOKE EXECUTE ON FUNCTION public.current_app_user_id() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.current_role_name()   FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.is_admin()            FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.current_app_user_id() TO authenticated;
GRANT  EXECUTE ON FUNCTION public.current_role_name()   TO authenticated;
GRANT  EXECUTE ON FUNCTION public.is_admin()            TO authenticated;

-- El trigger solo lo ejecuta el sistema; nadie lo llama por la API
REVOKE EXECUTE ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Cerrar el acceso directo a tablas (todo pasa por las funciones RPC)
--    Las funciones SECURITY DEFINER las ejecuta el owner (postgres) y no
--    se ven afectadas por estos REVOKE ni por RLS.
-- ---------------------------------------------------------------------------
REVOKE ALL ON public.users            FROM anon, authenticated;
REVOKE ALL ON public.questions        FROM anon, authenticated;
REVOKE ALL ON public.answers          FROM anon, authenticated;
REVOKE ALL ON public.question_authors FROM anon, authenticated;
REVOKE ALL ON public.roles            FROM anon, authenticated;
REVOKE ALL ON public.family_groups    FROM anon, authenticated;

ALTER TABLE public.users            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.questions        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.answers          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.question_authors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.roles            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.family_groups    ENABLE ROW LEVEL SECURITY;

-- Cada usuario puede leer únicamente su propio perfil (para pintar la UI)
GRANT SELECT ON public.users TO authenticated;
DROP POLICY IF EXISTS "own profile" ON public.users;
CREATE POLICY "own profile" ON public.users
  FOR SELECT TO authenticated
  USING (auth_id = auth.uid());

-- Sin políticas de INSERT/UPDATE/DELETE: nadie puede cambiarse el rol por la API.
-- questions / answers / question_authors / roles / family_groups:
-- RLS activo sin políticas = denegado para clientes (solo accesibles vía RPC).

-- ---------------------------------------------------------------------------
-- 3. Catálogos de lectura pública (para llenar selects en el formulario)
-- ---------------------------------------------------------------------------
ALTER TABLE public.categories  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.frequencies ENABLE ROW LEVEL SECURITY;

GRANT SELECT ON public.categories, public.frequencies TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.categories, public.frequencies FROM anon, authenticated;

DROP POLICY IF EXISTS "read categories" ON public.categories;
CREATE POLICY "read categories" ON public.categories
  FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "read frequencies" ON public.frequencies;
CREATE POLICY "read frequencies" ON public.frequencies
  FOR SELECT TO authenticated USING (true);