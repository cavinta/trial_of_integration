-- ============================================================================
-- RideWise Migration 004: Whole-ID Capture Persistence & Duplicate Face/ID Guard
-- Run this in Supabase Dashboard -> SQL Editor after 003_identity_verification_storage.sql
-- ============================================================================

-- 1. Allow saving the whole ID card immediately upon capture (before live face scan)
--    and store privacy-preserving hashes & face embeddings for duplicate checks.
alter table public.identity_verifications
  alter column live_face_storage_path drop not null,
  alter column similarity_score drop not null,
  alter column verified_at drop not null;

alter table public.identity_verifications
  add column if not exists id_card_sha256 text,
  add column if not exists id_card_dhash text,
  add column if not exists id_face_embedding double precision[],
  add column if not exists live_face_embedding double precision[];

create index if not exists identity_verifications_id_sha256_idx
  on public.identity_verifications (id_card_sha256);

create index if not exists identity_verifications_id_dhash_idx
  on public.identity_verifications (id_card_dhash);

-- 2. Helper functions for 64-bit perceptual dHash Hamming distance and cosine similarity
create or replace function public.hex64_hamming_distance(p_a text, p_b text)
returns integer
language plpgsql
immutable
as $$
declare
  v_a bytea;
  v_b bytea;
  v_dist integer := 0;
  v_i integer;
begin
  if p_a is null or p_b is null or length(p_a) <> 16 or length(p_b) <> 16 then
    return 64;
  end if;
  v_a := decode(p_a, 'hex');
  v_b := decode(p_b, 'hex');
  for v_i in 0..63 loop
    if get_bit(v_a, v_i) <> get_bit(v_b, v_i) then
      v_dist := v_dist + 1;
    end if;
  end loop;
  return v_dist;
exception when others then
  return 64;
end;
$$;

create or replace function public.embedding_cosine_similarity(
  p_a double precision[],
  p_b double precision[]
)
returns double precision
language plpgsql
immutable
as $$
declare
  v_len integer;
  v_i integer;
  v_dot double precision := 0;
  v_na double precision := 0;
  v_nb double precision := 0;
begin
  if p_a is null or p_b is null then
    return 0;
  end if;
  v_len := least(
    coalesce(array_length(p_a, 1), 0),
    coalesce(array_length(p_b, 1), 0)
  );
  if v_len = 0 then
    return 0;
  end if;
  for v_i in 1..v_len loop
    v_dot := v_dot + (p_a[v_i] * p_b[v_i]);
    v_na := v_na + (p_a[v_i] * p_a[v_i]);
    v_nb := v_nb + (p_b[v_i] * p_b[v_i]);
  end loop;
  if v_na < 1e-12 or v_nb < 1e-12 then
    return 0;
  end if;
  return v_dot / (sqrt(v_na) * sqrt(v_nb));
end;
$$;

-- 3. Privacy-preserving RPC to detect duplicate face or ID photo across accounts
--    without exposing other users' rows or storage paths under RLS.
create or replace function public.check_identity_duplicates(
  p_id_card_sha256 text default null,
  p_id_card_dhash text default null,
  p_id_face_embedding double precision[] default null,
  p_live_face_embedding double precision[] default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_sha text := nullif(lower(trim(coalesce(p_id_card_sha256, ''))), '');
  v_dhash text := nullif(lower(trim(coalesce(p_id_card_dhash, ''))), '');
  v_id_dup boolean := false;
  v_face_dup boolean := false;
  v_cos_threshold constant double precision := 0.58;
  v_dhash_max_dist constant integer := 6;
  v_row record;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  for v_row in
    select
      id_card_sha256,
      id_card_dhash,
      id_face_embedding,
      live_face_embedding
    from public.identity_verifications
    where user_id <> v_uid
  loop
    if not v_id_dup then
      if v_sha is not null and v_row.id_card_sha256 is not null and
         lower(v_row.id_card_sha256) = v_sha then
        v_id_dup := true;
      elsif v_dhash is not null and v_row.id_card_dhash is not null and
            public.hex64_hamming_distance(v_row.id_card_dhash, v_dhash) <= v_dhash_max_dist then
        v_id_dup := true;
      end if;
    end if;

    if not v_face_dup then
      if p_id_face_embedding is not null then
        if (v_row.id_face_embedding is not null and
            public.embedding_cosine_similarity(p_id_face_embedding, v_row.id_face_embedding) >= v_cos_threshold)
           or
           (v_row.live_face_embedding is not null and
            public.embedding_cosine_similarity(p_id_face_embedding, v_row.live_face_embedding) >= v_cos_threshold) then
          v_face_dup := true;
        end if;
      end if;

      if not v_face_dup and p_live_face_embedding is not null then
        if (v_row.live_face_embedding is not null and
            public.embedding_cosine_similarity(p_live_face_embedding, v_row.live_face_embedding) >= v_cos_threshold)
           or
           (v_row.id_face_embedding is not null and
            public.embedding_cosine_similarity(p_live_face_embedding, v_row.id_face_embedding) >= v_cos_threshold) then
          v_face_dup := true;
        end if;
      end if;
    end if;

    exit when v_id_dup and v_face_dup;
  end loop;

  return jsonb_build_object(
    'id_already_registered', v_id_dup,
    'face_already_registered', v_face_dup
  );
end;
$$;

grant execute on function public.check_identity_duplicates(
  text,
  text,
  double precision[],
  double precision[]
) to authenticated;
