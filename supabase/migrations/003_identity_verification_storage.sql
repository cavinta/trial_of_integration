-- ============================================================================
-- RideWise Migration 003: Identity Verification Table & Private Storage Bucket
-- Run this in Supabase Dashboard -> SQL Editor
-- ============================================================================

-- 1. Persisted Identity Verification Records (1 active record per user)
create table if not exists public.identity_verifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  id_document_type text not null,
  id_card_storage_path text not null,
  id_face_storage_path text,
  live_face_storage_path text not null,
  similarity_score double precision not null,
  liveness_verified boolean not null default false,
  verified_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists identity_verifications_user_id_idx
  on public.identity_verifications (user_id);

drop trigger if exists trg_identity_verifications_updated_at
  on public.identity_verifications;
create trigger trg_identity_verifications_updated_at
  before update on public.identity_verifications
  for each row
  execute function public.set_updated_at();

-- 2. Row Level Security & Grants
alter table public.identity_verifications enable row level security;

drop policy if exists "Users can view own identity verification"
  on public.identity_verifications;
create policy "Users can view own identity verification"
  on public.identity_verifications for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "Users can insert own identity verification"
  on public.identity_verifications;
create policy "Users can insert own identity verification"
  on public.identity_verifications for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "Users can update own identity verification"
  on public.identity_verifications;
create policy "Users can update own identity verification"
  on public.identity_verifications for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Users can delete own identity verification"
  on public.identity_verifications;
create policy "Users can delete own identity verification"
  on public.identity_verifications for delete
  to authenticated
  using (auth.uid() = user_id);

grant select, insert, update, delete
  on table public.identity_verifications to authenticated;

-- 3. Private Storage Bucket & Policies for Captured ID + Scanned Live Face
insert into storage.buckets (id, name, public, file_size_limit)
values ('identity-verifications', 'identity-verifications', false, 10485760)
on conflict (id) do nothing;

drop policy if exists "Users can upload own identity verification media"
  on storage.objects;
create policy "Users can upload own identity verification media"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'identity-verifications'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "Users can view own identity verification media"
  on storage.objects;
create policy "Users can view own identity verification media"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'identity-verifications'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "Users can delete own identity verification media"
  on storage.objects;
create policy "Users can delete own identity verification media"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'identity-verifications'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
