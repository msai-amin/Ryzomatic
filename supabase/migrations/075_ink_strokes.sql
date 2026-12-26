-- Handwritten ink on PDF pages (Apple Pencil and other styluses).
-- One row per stroke. Strokes are immutable: they are inserted and deleted,
-- never updated, so devices can merge without conflicts.

CREATE TABLE IF NOT EXISTS public.user_ink_strokes (
  id UUID PRIMARY KEY,                 -- generated on the device
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  book_id UUID NOT NULL REFERENCES public.user_books(id) ON DELETE CASCADE,
  page_number INTEGER NOT NULL CHECK (page_number >= 1),
  tool TEXT NOT NULL CHECK (tool IN ('pen', 'highlighter')),
  color TEXT NOT NULL,
  size REAL NOT NULL CHECK (size > 0),
  points JSONB NOT NULL,               -- [[x, y, pressure], ...]; the unrotated page is 1000 wide
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()  -- when it was drawn; sets stacking order
);

CREATE INDEX IF NOT EXISTS idx_user_ink_strokes_book
  ON public.user_ink_strokes (book_id, user_id, created_at, id);
CREATE INDEX IF NOT EXISTS idx_user_ink_strokes_user
  ON public.user_ink_strokes (user_id);

ALTER TABLE public.user_ink_strokes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can read own ink" ON public.user_ink_strokes;
CREATE POLICY "Users can read own ink" ON public.user_ink_strokes
  FOR SELECT USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS "Users can create own ink" ON public.user_ink_strokes;
CREATE POLICY "Users can create own ink" ON public.user_ink_strokes
  FOR INSERT WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS "Users can delete own ink" ON public.user_ink_strokes;
CREATE POLICY "Users can delete own ink" ON public.user_ink_strokes
  FOR DELETE USING ((select auth.uid()) = user_id);
