-- Adds optional watchword and foreword author/sign-off fields to each annual
-- edition so the Foreword screen and management portal can display and edit
-- the full front-matter of every annual book (Conference Theme, Watchword,
-- Foreword text, and Directorate sign-off).

alter table public.devotional_year
  add column if not exists watchword text,
  add column if not exists foreword_author text;

comment on column public.devotional_year.watchword is
  'Annual Conference Watchword printed alongside the Foreword.';
comment on column public.devotional_year.foreword_author is
  'Sign-off lines for the Foreword author (name, office, address).';
