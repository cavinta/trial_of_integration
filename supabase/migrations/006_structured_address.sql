-- ============================================================================
-- RideWise Migration 006: Standardized Philippine Address Fields
-- (Province -> City/Municipality -> Barangay + free-text street/unit line)
-- Run this in Supabase Dashboard -> SQL Editor after 005_profile_address.sql
-- ============================================================================

-- 1. Personal profile structured address columns + street/unit line
alter table public.profiles
  add column if not exists province text not null default '',
  add column if not exists province_code text,
  add column if not exists city_municipality text not null default '',
  add column if not exists city_municipality_code text,
  add column if not exists barangay text not null default '',
  add column if not exists barangay_code text,
  add column if not exists street_address text not null default '';

create index if not exists profiles_province_city_code_idx
  on public.profiles (province_code, city_municipality_code);

create index if not exists profiles_city_barangay_code_idx
  on public.profiles (city_municipality_code, barangay_code);

-- 2. Bicycle fitter business structured address + street/unit line
alter table public.bicycle_fitter_profiles
  add column if not exists business_province text,
  add column if not exists business_province_code text,
  add column if not exists business_city_municipality text,
  add column if not exists business_city_municipality_code text,
  add column if not exists business_barangay text,
  add column if not exists business_barangay_code text,
  add column if not exists business_street_address text;

create index if not exists fitter_profiles_business_province_city_code_idx
  on public.bicycle_fitter_profiles (business_province_code, business_city_municipality_code);

-- 3. Update auth signup trigger to persist structured address metadata
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_username text;
  v_first_name text;
  v_last_name text;
  v_mobile text;
  v_dob date;
  v_gender text;
  v_province text;
  v_province_code text;
  v_city text;
  v_city_code text;
  v_barangay text;
  v_barangay_code text;
  v_street text;
  v_address text;
  v_roles jsonb;
  v_role text;
  v_has_aspirant boolean := false;
  v_has_cyclist boolean := false;
  v_has_fitter boolean := false;
begin
  v_username := regexp_replace(trim(coalesce(v_meta->>'username', '')), '^@', '');
  if v_username = '' then
    v_username := split_part(coalesce(new.email, new.id::text), '@', 1);
  end if;

  v_first_name := upper(trim(coalesce(v_meta->>'first_name', '')));
  v_last_name := upper(trim(coalesce(v_meta->>'last_name', '')));
  v_mobile := trim(coalesce(v_meta->>'mobile_number', ''));
  v_gender := trim(coalesce(v_meta->>'gender', 'Prefer not to say'));

  v_province := trim(coalesce(v_meta->>'province', ''));
  v_province_code := nullif(trim(coalesce(v_meta->>'province_code', '')), '');
  v_city := trim(coalesce(v_meta->>'city_municipality', ''));
  v_city_code := nullif(trim(coalesce(v_meta->>'city_municipality_code', '')), '');
  v_barangay := trim(coalesce(v_meta->>'barangay', ''));
  v_barangay_code := nullif(trim(coalesce(v_meta->>'barangay_code', '')), '');
  v_street := trim(coalesce(v_meta->>'street_address', ''));

  v_address := trim(coalesce(v_meta->>'address', ''));
  if v_address = '' then
    v_address := array_to_string(
      array_remove(
        array[
          nullif(v_street, ''),
          case when v_barangay <> '' then 'Brgy. ' || v_barangay else null end,
          nullif(v_city, ''),
          nullif(v_province, '')
        ],
        null
      ),
      ', '
    );
  end if;

  begin
    v_dob := (v_meta->>'date_of_birth')::date;
  exception when others then
    v_dob := date '2000-01-01';
  end;
  if v_dob is null then
    v_dob := date '2000-01-01';
  end if;

  insert into public.profiles (
    id,
    username,
    first_name,
    last_name,
    email,
    mobile_number,
    date_of_birth,
    gender,
    address,
    province,
    province_code,
    city_municipality,
    city_municipality_code,
    barangay,
    barangay_code,
    street_address
  ) values (
    new.id,
    v_username,
    v_first_name,
    v_last_name,
    lower(trim(coalesce(new.email, ''))),
    v_mobile,
    v_dob,
    v_gender,
    v_address,
    v_province,
    v_province_code,
    v_city,
    v_city_code,
    v_barangay,
    v_barangay_code,
    v_street
  )
  on conflict (id) do nothing;

  v_roles := v_meta->'roles';
  if jsonb_typeof(v_roles) = 'array' and jsonb_array_length(v_roles) > 0 then
    for v_role in select jsonb_array_elements_text(v_roles) loop
      if v_role = 'aspirant' then
        v_has_aspirant := true;
      elsif v_role = 'cyclist' then
        v_has_cyclist := true;
      elsif v_role = 'fitter' then
        v_has_fitter := true;
      end if;
    end loop;
  end if;

  if not (v_has_aspirant or v_has_cyclist or v_has_fitter) then
    v_has_cyclist := true;
  end if;

  if v_has_aspirant then
    insert into public.user_roles (user_id, role) values (new.id, 'aspirant')
    on conflict do nothing;
    insert into public.aspirant_profiles (user_id) values (new.id)
    on conflict do nothing;
  else
    if v_has_cyclist then
      insert into public.user_roles (user_id, role) values (new.id, 'cyclist')
      on conflict do nothing;
      insert into public.cyclist_profiles (user_id) values (new.id)
      on conflict do nothing;
    end if;
    if v_has_fitter then
      insert into public.user_roles (user_id, role) values (new.id, 'fitter')
      on conflict do nothing;
      insert into public.bicycle_fitter_profiles (user_id) values (new.id)
      on conflict do nothing;
    end if;
  end if;

  return new;
end;
$$;
