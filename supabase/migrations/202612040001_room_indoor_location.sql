-- GSTU Smart Attendance - Room-based Indoor Location System Migration
-- Preserves all existing tables, users, courses, sessions, and historical attendance records.
-- Replaces BLE attendance checks with room-based indoor positioning, floor-plan management,
-- profile editing, and teacher review-and-finalize workflows.

-- ---------------------------------------------------------------------------
-- 1. Indoor Location Configuration (Admin Panel only; extends settings table)
-- ---------------------------------------------------------------------------
alter table public.settings
  add column if not exists preferred_mode text not null default 'auto'
    check (preferred_mode in ('auto', 'wifi_rtt', 'wifi_fingerprint', 'assisted_manual')),
  add column if not exists min_confidence_score numeric(4, 3) not null default 0.650
    check (min_confidence_score between 0 and 1),
  add column if not exists rssi_match_tolerance_db integer not null default 12
    check (rssi_match_tolerance_db between 3 and 40),
  add column if not exists require_building_geofence boolean not null default true,
  add column if not exists allow_uncertain_for_review boolean not null default true;

-- ---------------------------------------------------------------------------
-- 2. Buildings, Floors, Rooms, APs, Calibration Fingerprints & Assignments
-- ---------------------------------------------------------------------------
create table if not exists public.buildings (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text not null unique,
  latitude double precision not null,
  longitude double precision not null,
  geofence_radius_m double precision not null default 120 check (geofence_radius_m > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.floors (
  id uuid primary key default gen_random_uuid(),
  building_id uuid not null references public.buildings(id) on delete cascade,
  floor_number integer not null,
  name text not null,
  width_m double precision not null default 40 check (width_m > 0),
  length_m double precision not null default 30 check (length_m > 0),
  elevation_m double precision not null default 0,
  created_at timestamptz not null default now(),
  unique (building_id, floor_number)
);

create table if not exists public.rooms (
  id uuid primary key default gen_random_uuid(),
  building_id uuid not null references public.buildings(id) on delete cascade,
  floor_id uuid not null references public.floors(id) on delete cascade,
  code text not null,
  name text not null,
  center_lat double precision not null default 0,
  center_lon double precision not null default 0,
  width_m double precision not null default 8 check (width_m > 0),
  length_m double precision not null default 10 check (length_m > 0),
  height_m double precision not null default 3.2 check (height_m > 0),
  origin_x_m double precision not null default 2,
  origin_y_m double precision not null default 2,
  rotation_deg double precision not null default 0,
  boundary_type text not null default 'rectangle' check (boundary_type in ('rectangle', 'polygon')),
  boundary_points jsonb not null default '[]'::jsonb,
  positioning_mode text not null default 'auto'
    check (positioning_mode in ('auto', 'wifi_rtt', 'wifi_fingerprint', 'assisted_manual')),
  min_confidence_score numeric(4, 3) not null default 0.650 check (min_confidence_score between 0 and 1),
  late_after_minutes integer not null default 10 check (late_after_minutes >= 0),
  attendance_threshold integer not null default 75 check (attendance_threshold between 0 and 100),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (floor_id, code)
);

create index if not exists rooms_building_floor_idx on public.rooms(building_id, floor_id);

create table if not exists public.room_access_points (
  id uuid primary key default gen_random_uuid(),
  building_id uuid not null references public.buildings(id) on delete cascade,
  floor_id uuid not null references public.floors(id) on delete cascade,
  room_id uuid references public.rooms(id) on delete set null,
  bssid text not null,
  ssid text not null default '',
  pos_x_m double precision not null default 0,
  pos_y_m double precision not null default 0,
  pos_z_m double precision not null default 2.5,
  supports_rtt boolean not null default false,
  created_at timestamptz not null default now(),
  unique (floor_id, bssid)
);

create table if not exists public.room_wifi_fingerprints (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  captured_by uuid references public.users(id) on delete set null,
  samples jsonb not null default '[]'::jsonb,
  device_model text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists room_fp_room_idx on public.room_wifi_fingerprints(room_id, created_at desc);

create table if not exists public.room_assignments (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  assignment_role text not null check (assignment_role in ('teacher', 'student')),
  assigned_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (room_id, user_id)
);

create index if not exists room_assignments_user_idx on public.room_assignments(user_id);

-- Link courses and sessions to rooms non-destructively
alter table public.courses
  add column if not exists room_id uuid references public.rooms(id) on delete set null;

alter table public.class_sessions
  add column if not exists room_id uuid references public.rooms(id) on delete set null,
  add column if not exists finalized_at timestamptz;

-- Allow indoor location attendance methods alongside legacy 'ble', 'manual', 'roll_call'
alter table public.attendance_records
  drop constraint if exists attendance_records_method_check;

alter table public.attendance_records
  add constraint attendance_records_method_check
  check (method in ('ble', 'indoor_location', 'wifi_rtt', 'wifi_fingerprint', 'assisted_manual', 'manual', 'roll_call'));

-- ---------------------------------------------------------------------------
-- 3. Ephemeral Session Room Detection Probes (Scoped per session & role)
-- ---------------------------------------------------------------------------
create table if not exists public.session_device_detections (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.class_sessions(id) on delete cascade,
  student_id uuid not null references public.users(id) on delete cascade,
  device_id uuid not null references public.devices(id) on delete cascade,
  presence_state text not null default 'uncertain'
    check (presence_state in ('detected', 'undetected', 'offline', 'uncertain')),
  positioning_method text not null default 'uncalibrated',
  confidence_score numeric(4, 3) not null default 0 check (confidence_score between 0 and 1),
  computed_x_m double precision,
  computed_y_m double precision,
  distance_from_room_m double precision,
  signal_summary jsonb not null default '{}'::jsonb,
  consent_granted_at timestamptz not null default now(),
  teacher_decision text not null default 'pending'
    check (teacher_decision in ('pending', 'confirmed', 'rejected')),
  client_request_id text,
  detected_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (session_id, student_id),
  unique (client_request_id)
);

create index if not exists session_detections_session_idx
  on public.session_device_detections(session_id, presence_state);

drop trigger if exists buildings_touch_updated_at on public.buildings;
create trigger buildings_touch_updated_at
before update on public.buildings
for each row execute function public.touch_updated_at();

drop trigger if exists rooms_touch_updated_at on public.rooms;
create trigger rooms_touch_updated_at
before update on public.rooms
for each row execute function public.touch_updated_at();

drop trigger if exists session_detections_touch_updated_at on public.session_device_detections;
create trigger session_detections_touch_updated_at
before update on public.session_device_detections
for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- 4. Profile Editing & Admin User Management RPCs
-- ---------------------------------------------------------------------------
create or replace function public.update_my_profile(
  p_full_name text,
  p_full_name_bn text default '',
  p_phone text default '',
  p_email text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated.';
  end if;
  if coalesce(trim(p_full_name), '') = '' then
    raise exception 'Full name cannot be empty.';
  end if;

  select * into v_user from public.users where id = auth.uid();
  if not found then
    raise exception 'User not found.';
  end if;

  update public.users
  set full_name = trim(p_full_name),
      full_name_bn = coalesce(trim(p_full_name_bn), full_name_bn),
      phone = coalesce(trim(p_phone), phone),
      email = case
        when coalesce(trim(p_email), '') <> '' then trim(p_email)
        else email
      end
  where id = auth.uid();

  perform public.log_audit(
    'profile_updated',
    jsonb_build_object('user_id', auth.uid(), 'role', v_user.role)
  );

  return public.get_my_profile();
end;
$$;

create or replace function public.admin_list_users()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;

  return coalesce((
    select jsonb_agg(
      to_jsonb(u) || jsonb_build_object(
        'departments', case when d.id is null then '{}'::jsonb else jsonb_build_object('name', d.name) end,
        'semesters', case when s.id is null then '{}'::jsonb else jsonb_build_object('name', s.name) end,
        'devices', case when dv.id is null then '{}'::jsonb else jsonb_build_object('status', dv.status) end
      )
      order by u.role, u.full_name
    )
    from public.users u
    left join public.departments d on d.id = u.department_id
    left join public.semesters s on s.id = u.current_semester_id
    left join public.devices dv on dv.user_id = u.id
  ), '[]'::jsonb);
end;
$$;

create or replace function public.admin_update_indoor_config(
  p_attendance_threshold integer,
  p_late_after_minutes integer,
  p_offline_grace_seconds integer,
  p_preferred_mode text,
  p_min_confidence_score numeric,
  p_rssi_match_tolerance_db integer,
  p_require_building_geofence boolean,
  p_allow_uncertain_for_review boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.settings%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;

  update public.settings
  set attendance_threshold = p_attendance_threshold,
      late_after_minutes = p_late_after_minutes,
      offline_grace_seconds = p_offline_grace_seconds,
      preferred_mode = p_preferred_mode,
      min_confidence_score = p_min_confidence_score,
      rssi_match_tolerance_db = p_rssi_match_tolerance_db,
      require_building_geofence = p_require_building_geofence,
      allow_uncertain_for_review = p_allow_uncertain_for_review,
      updated_at = now()
  where id = 1
  returning * into v_row;

  perform public.log_audit(
    'indoor_config_updated',
    jsonb_build_object('mode', p_preferred_mode, 'min_confidence', p_min_confidence_score)
  );

  return to_jsonb(v_row);
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Admin Building, Floor, Room & Calibration RPCs
-- ---------------------------------------------------------------------------
create or replace function public.admin_upsert_building(
  p_id uuid default null,
  p_name text default '',
  p_code text default '',
  p_latitude double precision default 0,
  p_longitude double precision default 0,
  p_geofence_radius_m double precision default 120
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.buildings%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  if coalesce(trim(p_name), '') = '' or coalesce(trim(p_code), '') = '' then
    raise exception 'Building name and code are required.';
  end if;

  if p_id is null then
    insert into public.buildings (name, code, latitude, longitude, geofence_radius_m)
    values (trim(p_name), upper(trim(p_code)), p_latitude, p_longitude, greatest(p_geofence_radius_m, 10))
    returning * into v_row;
  else
    update public.buildings
    set name = trim(p_name),
        code = upper(trim(p_code)),
        latitude = p_latitude,
        longitude = p_longitude,
        geofence_radius_m = greatest(p_geofence_radius_m, 10)
    where id = p_id
    returning * into v_row;
  end if;

  perform public.log_audit('building_saved', jsonb_build_object('building_id', v_row.id, 'code', v_row.code));
  return to_jsonb(v_row);
end;
$$;

create or replace function public.admin_upsert_floor(
  p_id uuid default null,
  p_building_id uuid default null,
  p_floor_number integer default 1,
  p_name text default '',
  p_width_m double precision default 40,
  p_length_m double precision default 30,
  p_elevation_m double precision default 0
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.floors%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  if p_building_id is null or not exists (select 1 from public.buildings where id = p_building_id) then
    raise exception 'Building not found.';
  end if;

  if p_id is null then
    insert into public.floors (building_id, floor_number, name, width_m, length_m, elevation_m)
    values (
      p_building_id,
      p_floor_number,
      coalesce(nullif(trim(p_name), ''), 'Floor ' || p_floor_number),
      greatest(p_width_m, 5),
      greatest(p_length_m, 5),
      p_elevation_m
    )
    returning * into v_row;
  else
    update public.floors
    set floor_number = p_floor_number,
        name = coalesce(nullif(trim(p_name), ''), 'Floor ' || p_floor_number),
        width_m = greatest(p_width_m, 5),
        length_m = greatest(p_length_m, 5),
        elevation_m = p_elevation_m
    where id = p_id
    returning * into v_row;
  end if;

  perform public.log_audit('floor_saved', jsonb_build_object('floor_id', v_row.id, 'building_id', v_row.building_id));
  return to_jsonb(v_row);
end;
$$;

create or replace function public.admin_upsert_room(
  p_id uuid default null,
  p_building_id uuid default null,
  p_floor_id uuid default null,
  p_code text default '',
  p_name text default '',
  p_center_lat double precision default 0,
  p_center_lon double precision default 0,
  p_width_m double precision default 8,
  p_length_m double precision default 10,
  p_height_m double precision default 3.2,
  p_origin_x_m double precision default 2,
  p_origin_y_m double precision default 2,
  p_rotation_deg double precision default 0,
  p_boundary_type text default 'rectangle',
  p_boundary_points jsonb default '[]'::jsonb,
  p_positioning_mode text default 'auto',
  p_min_confidence_score numeric default 0.65,
  p_late_after_minutes integer default 10,
  p_attendance_threshold integer default 75
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.rooms%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  if p_building_id is null or p_floor_id is null then
    raise exception 'Building and floor are required.';
  end if;
  if coalesce(trim(p_code), '') = '' or coalesce(trim(p_name), '') = '' then
    raise exception 'Room code and name are required.';
  end if;

  if p_id is null then
    insert into public.rooms (
      building_id, floor_id, code, name, center_lat, center_lon,
      width_m, length_m, height_m, origin_x_m, origin_y_m, rotation_deg,
      boundary_type, boundary_points, positioning_mode, min_confidence_score,
      late_after_minutes, attendance_threshold
    )
    values (
      p_building_id, p_floor_id, upper(trim(p_code)), trim(p_name),
      p_center_lat, p_center_lon, greatest(p_width_m, 1), greatest(p_length_m, 1),
      greatest(p_height_m, 1.5), p_origin_x_m, p_origin_y_m, p_rotation_deg,
      coalesce(p_boundary_type, 'rectangle'), coalesce(p_boundary_points, '[]'::jsonb),
      coalesce(p_positioning_mode, 'auto'), p_min_confidence_score,
      p_late_after_minutes, p_attendance_threshold
    )
    returning * into v_row;
  else
    update public.rooms
    set building_id = p_building_id,
        floor_id = p_floor_id,
        code = upper(trim(p_code)),
        name = trim(p_name),
        center_lat = p_center_lat,
        center_lon = p_center_lon,
        width_m = greatest(p_width_m, 1),
        length_m = greatest(p_length_m, 1),
        height_m = greatest(p_height_m, 1.5),
        origin_x_m = p_origin_x_m,
        origin_y_m = p_origin_y_m,
        rotation_deg = p_rotation_deg,
        boundary_type = coalesce(p_boundary_type, 'rectangle'),
        boundary_points = coalesce(p_boundary_points, '[]'::jsonb),
        positioning_mode = coalesce(p_positioning_mode, 'auto'),
        min_confidence_score = p_min_confidence_score,
        late_after_minutes = p_late_after_minutes,
        attendance_threshold = p_attendance_threshold
    where id = p_id
    returning * into v_row;
  end if;

  perform public.log_audit('room_saved', jsonb_build_object('room_id', v_row.id, 'code', v_row.code));
  return to_jsonb(v_row);
end;
$$;

create or replace function public.admin_assign_room_users(
  p_room_id uuid,
  p_teacher_ids uuid[] default '{}',
  p_student_ids uuid[] default '{}'
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  if not exists (select 1 from public.rooms where id = p_room_id) then
    raise exception 'Room not found.';
  end if;

  delete from public.room_assignments where room_id = p_room_id;

  foreach v_uid in array coalesce(p_teacher_ids, '{}') loop
    insert into public.room_assignments (room_id, user_id, assignment_role, assigned_by)
    values (p_room_id, v_uid, 'teacher', auth.uid())
    on conflict (room_id, user_id) do nothing;
  end loop;

  foreach v_uid in array coalesce(p_student_ids, '{}') loop
    insert into public.room_assignments (room_id, user_id, assignment_role, assigned_by)
    values (p_room_id, v_uid, 'student', auth.uid())
    on conflict (room_id, user_id) do nothing;
  end loop;

  perform public.log_audit(
    'room_assignments_updated',
    jsonb_build_object(
      'room_id', p_room_id,
      'teachers', coalesce(array_length(p_teacher_ids, 1), 0),
      'students', coalesce(array_length(p_student_ids, 1), 0)
    )
  );
end;
$$;

create or replace function public.admin_record_room_fingerprint(
  p_room_id uuid,
  p_samples jsonb,
  p_device_model text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.room_wifi_fingerprints%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  if not exists (select 1 from public.rooms where id = p_room_id) then
    raise exception 'Room not found.';
  end if;

  insert into public.room_wifi_fingerprints (room_id, captured_by, samples, device_model)
  values (p_room_id, auth.uid(), coalesce(p_samples, '[]'::jsonb), coalesce(p_device_model, ''))
  returning * into v_row;

  perform public.log_audit('room_fingerprint_captured', jsonb_build_object('room_id', p_room_id));
  return to_jsonb(v_row);
end;
$$;

create or replace function public.admin_upsert_room_ap(
  p_building_id uuid,
  p_floor_id uuid,
  p_room_id uuid,
  p_bssid text,
  p_ssid text,
  p_pos_x_m double precision,
  p_pos_y_m double precision,
  p_supports_rtt boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.room_access_points%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;

  insert into public.room_access_points (
    building_id, floor_id, room_id, bssid, ssid, pos_x_m, pos_y_m, supports_rtt
  )
  values (
    p_building_id, p_floor_id, p_room_id, lower(trim(p_bssid)),
    coalesce(p_ssid, ''), p_pos_x_m, p_pos_y_m, coalesce(p_supports_rtt, false)
  )
  on conflict (floor_id, bssid) do update set
    room_id = excluded.room_id,
    ssid = excluded.ssid,
    pos_x_m = excluded.pos_x_m,
    pos_y_m = excluded.pos_y_m,
    supports_rtt = excluded.supports_rtt
  returning * into v_row;

  return to_jsonb(v_row);
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Room-Based Session Start, Probe Verification, Live Review & Finalization
-- ---------------------------------------------------------------------------
create or replace function public.start_room_session(
  p_course_id uuid,
  p_room_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_course public.courses%rowtype;
  v_session public.class_sessions%rowtype;
  v_settings public.settings%rowtype;
  v_room_id uuid;
  v_open record;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if v_course.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this course.';
  end if;

  v_room_id := coalesce(p_room_id, v_course.room_id);
  if v_room_id is not null and not exists (select 1 from public.rooms where id = v_room_id) then
    raise exception 'Selected room not found.';
  end if;

  select * into v_settings from public.settings where id = 1;

  for v_open in
    select id from public.class_sessions
    where course_id = p_course_id and status = 'open'
  loop
    perform public._close_session(v_open.id);
  end loop;

  insert into public.class_sessions (
    course_id, teacher_id, room_id, short_id, session_secret, starts_at, ends_at,
    status, token_ttl_seconds, late_after_minutes, rssi_threshold
  )
  values (
    p_course_id, v_course.teacher_id, v_room_id, 0,
    encode(extensions.gen_random_bytes(16), 'hex'),
    now(), now() + interval '3 hours', 'open',
    30, coalesce(v_settings.late_after_minutes, 10), -70
  )
  returning * into v_session;

  perform public.log_audit(
    'room_session_started',
    jsonb_build_object('session_id', v_session.id, 'course_id', p_course_id, 'room_id', v_room_id)
  );

  return public.session_json(v_session.id);
end;
$$;

create or replace function public.submit_room_presence_probe(
  p_session_id uuid,
  p_room_id uuid,
  p_presence_state text,
  p_positioning_method text,
  p_confidence_score numeric,
  p_computed_x_m double precision default null,
  p_computed_y_m double precision default null,
  p_distance_from_room_m double precision default null,
  p_signal_summary jsonb default '{}'::jsonb,
  p_device_signature text default '',
  p_client_request_id text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_device public.devices%rowtype;
  v_expected_signature text;
  v_verified_state text;
  v_message text;
  v_settings public.settings%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated.';
  end if;

  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_session.status <> 'open' then
    raise exception 'This attendance session is closed.';
  end if;
  if not exists (
    select 1 from public.course_enrollments
    where course_id = v_session.course_id and student_id = auth.uid()
  ) then
    raise exception 'You are not enrolled in this course.';
  end if;

  select * into v_device from public.devices
  where user_id = auth.uid() and status = 'approved';
  if not found then
    raise exception 'Device is not approved. Bind this phone first.';
  end if;

  v_expected_signature := encode(
    extensions.hmac(
      convert_to(
        p_session_id::text || ':' || coalesce(p_room_id::text, '') || ':' || coalesce(p_client_request_id, ''),
        'UTF8'
      ),
      convert_to(v_device.device_secret, 'UTF8'),
      'sha256'
    ),
    'hex'
  );
  if lower(v_expected_signature) <> lower(coalesce(p_device_signature, '')) then
    raise exception 'Device signature is invalid.';
  end if;

  select * into v_settings from public.settings where id = 1;

  -- Server-side classification guard: never accept raw client 'detected' without adequate confidence & method
  if p_positioning_method in ('wifi_rtt', 'wifi_fingerprint')
     and p_confidence_score >= coalesce(v_settings.min_confidence_score, 0.65)
     and p_presence_state = 'detected' then
    v_verified_state := 'detected';
    v_message := 'Detected inside classroom. Pending teacher confirmation.';
  elsif p_presence_state = 'undetected' then
    v_verified_state := 'undetected';
    v_message := 'Outside selected classroom boundary.';
  else
    v_verified_state := 'uncertain';
    v_message := 'Location signal is uncertain. Teacher will review your status.';
  end if;

  insert into public.session_device_detections (
    session_id, student_id, device_id, presence_state, positioning_method,
    confidence_score, computed_x_m, computed_y_m, distance_from_room_m,
    signal_summary, consent_granted_at, client_request_id, detected_at
  )
  values (
    p_session_id, auth.uid(), v_device.id, v_verified_state,
    coalesce(p_positioning_method, 'uncalibrated'),
    least(greatest(coalesce(p_confidence_score, 0), 0), 1),
    p_computed_x_m, p_computed_y_m, p_distance_from_room_m,
    coalesce(p_signal_summary, '{}'::jsonb), now(),
    nullif(p_client_request_id, ''), now()
  )
  on conflict (session_id, student_id) do update set
    device_id = excluded.device_id,
    presence_state = excluded.presence_state,
    positioning_method = excluded.positioning_method,
    confidence_score = excluded.confidence_score,
    computed_x_m = excluded.computed_x_m,
    computed_y_m = excluded.computed_y_m,
    distance_from_room_m = excluded.distance_from_room_m,
    signal_summary = excluded.signal_summary,
    consent_granted_at = now(),
    detected_at = now();

  return jsonb_build_object(
    'status', case when v_verified_state = 'detected' then 'present' else 'partial' end,
    'presence_state', v_verified_state,
    'confidence_score', p_confidence_score,
    'positioning_method', p_positioning_method,
    'message', v_message,
    'duplicate', false
  );
end;
$$;

create or replace function public.get_session_detection_roster(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_entries jsonb;
  v_detected integer;
  v_uncertain integer;
  v_undetected integer;
  v_offline integer;
  v_present integer;
  v_late integer;
  v_absent integer;
begin
  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_session.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this session.';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'student_id', u.id,
    'student_code', u.student_id,
    'full_name', u.full_name,
    'status', a.status,
    'marked_at', a.marked_at,
    'method', coalesce(a.method, d.positioning_method, ''),
    'presence_state', coalesce(
      d.presence_state,
      case when dv.id is not null and dv.status = 'approved' then 'offline' else 'offline' end
    ),
    'positioning_method', coalesce(d.positioning_method, ''),
    'confidence_score', coalesce(d.confidence_score, 0),
    'teacher_decision', coalesce(d.teacher_decision, 'pending'),
    'is_device_bound', (dv.id is not null and dv.status = 'approved')
  ) order by u.student_id), '[]'::jsonb)
  into v_entries
  from public.course_enrollments e
  join public.users u on u.id = e.student_id
  left join public.devices dv on dv.user_id = u.id
  left join public.session_device_detections d
    on d.session_id = p_session_id and d.student_id = e.student_id
  left join public.attendance_records a
    on a.session_id = p_session_id and a.student_id = e.student_id
  where e.course_id = v_session.course_id;

  select
    count(*) filter (where coalesce(d.presence_state, 'offline') = 'detected'),
    count(*) filter (where coalesce(d.presence_state, 'offline') = 'uncertain'),
    count(*) filter (where coalesce(d.presence_state, 'offline') = 'undetected'),
    count(*) filter (where d.id is null or d.presence_state = 'offline')
  into v_detected, v_uncertain, v_undetected, v_offline
  from public.course_enrollments e
  left join public.session_device_detections d
    on d.session_id = p_session_id and d.student_id = e.student_id
  where e.course_id = v_session.course_id;

  select count(*) filter (where a.status = 'present'),
         count(*) filter (where a.status = 'late')
  into v_present, v_late
  from public.attendance_records a
  where a.session_id = p_session_id;

  v_absent := greatest(
    (select count(*) from public.course_enrollments where course_id = v_session.course_id)
      - v_present - v_late,
    0
  );

  return jsonb_build_object(
    'session', public.session_json(p_session_id),
    'entries', v_entries,
    'present_count', v_present,
    'late_count', v_late,
    'absent_count', v_absent,
    'detected_count', v_detected,
    'uncertain_count', v_uncertain,
    'undetected_count', v_undetected,
    'offline_count', v_offline
  );
end;
$$;

create or replace function public.finalize_room_session(
  p_session_id uuid,
  p_confirmed_student_ids uuid[] default null,
  p_late_student_ids uuid[] default '{}'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_student record;
  v_status text;
  v_method text;
begin
  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_session.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this session.';
  end if;

  for v_student in
    select e.student_id, d.presence_state, d.positioning_method
    from public.course_enrollments e
    left join public.session_device_detections d
      on d.session_id = p_session_id and d.student_id = e.student_id
    where e.course_id = v_session.course_id
  loop
    -- Preserve any explicit manual mark already saved during the session unless included here
    if exists (
      select 1 from public.attendance_records
      where session_id = p_session_id and student_id = v_student.student_id and is_manual = true
    ) then
      continue;
    end if;

    if v_student.student_id = any(coalesce(p_late_student_ids, '{}')) then
      v_status := 'late';
      v_method := coalesce(nullif(v_student.positioning_method, ''), 'indoor_location');
    elsif p_confirmed_student_ids is not null and v_student.student_id = any(p_confirmed_student_ids) then
      v_status := 'present';
      v_method := coalesce(nullif(v_student.positioning_method, ''), 'indoor_location');
    elsif p_confirmed_student_ids is null and v_student.presence_state = 'detected' then
      v_status := 'present';
      v_method := coalesce(nullif(v_student.positioning_method, ''), 'indoor_location');
    else
      v_status := 'absent';
      v_method := 'indoor_location';
    end if;

    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, is_manual
    )
    values (p_session_id, v_student.student_id, v_status, now(), v_method, false)
    on conflict (session_id, student_id) do update set
      status = excluded.status,
      marked_at = excluded.marked_at,
      method = excluded.method;

    update public.session_device_detections
    set teacher_decision = case when v_status in ('present', 'late') then 'confirmed' else 'rejected' end
    where session_id = p_session_id and student_id = v_student.student_id;
  end loop;

  update public.class_sessions
  set status = 'closed',
      closed_at = coalesce(closed_at, now()),
      finalized_at = now()
  where id = p_session_id;

  perform public.log_audit('room_session_finalized', jsonb_build_object('session_id', p_session_id));
  return public.session_json(p_session_id);
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. Row Level Security & Grants for New Tables and Functions
-- ---------------------------------------------------------------------------
alter table public.buildings enable row level security;
alter table public.floors enable row level security;
alter table public.rooms enable row level security;
alter table public.room_access_points enable row level security;
alter table public.room_wifi_fingerprints enable row level security;
alter table public.room_assignments enable row level security;
alter table public.session_device_detections enable row level security;

drop policy if exists buildings_read on public.buildings;
create policy buildings_read on public.buildings for select to authenticated using (true);

drop policy if exists floors_read on public.floors;
create policy floors_read on public.floors for select to authenticated using (true);

drop policy if exists rooms_read on public.rooms;
create policy rooms_read on public.rooms for select to authenticated using (true);

drop policy if exists room_aps_read on public.room_access_points;
create policy room_aps_read on public.room_access_points for select to authenticated using (true);

drop policy if exists room_fp_read on public.room_wifi_fingerprints;
create policy room_fp_read on public.room_wifi_fingerprints for select to authenticated using (true);

drop policy if exists room_assignments_read on public.room_assignments;
create policy room_assignments_read on public.room_assignments
for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists detections_read on public.session_device_detections;
create policy detections_read on public.session_device_detections
for select using (
  student_id = auth.uid()
  or public.is_admin()
  or public.is_session_teacher(session_id)
);

-- Block direct client mutations on new tables; force security-definer RPCs
drop policy if exists no_direct_write on public.buildings;
create policy no_direct_write on public.buildings for all using (false) with check (false);
drop policy if exists no_direct_write on public.floors;
create policy no_direct_write on public.floors for all using (false) with check (false);
drop policy if exists no_direct_write on public.rooms;
create policy no_direct_write on public.rooms for all using (false) with check (false);
drop policy if exists no_direct_write on public.room_access_points;
create policy no_direct_write on public.room_access_points for all using (false) with check (false);
drop policy if exists no_direct_write on public.room_wifi_fingerprints;
create policy no_direct_write on public.room_wifi_fingerprints for all using (false) with check (false);
drop policy if exists no_direct_write on public.room_assignments;
create policy no_direct_write on public.room_assignments for all using (false) with check (false);
drop policy if exists no_direct_write on public.session_device_detections;
create policy no_direct_write on public.session_device_detections for all using (false) with check (false);

grant select on public.buildings, public.floors, public.rooms,
  public.room_access_points, public.room_wifi_fingerprints,
  public.room_assignments, public.session_device_detections
  to authenticated;

grant execute on function public.update_my_profile(text, text, text, text) to authenticated;
grant execute on function public.admin_list_users() to authenticated;
grant execute on function public.admin_update_indoor_config(integer, integer, integer, text, numeric, integer, boolean, boolean) to authenticated;
grant execute on function public.admin_upsert_building(uuid, text, text, double precision, double precision, double precision) to authenticated;
grant execute on function public.admin_upsert_floor(uuid, uuid, integer, text, double precision, double precision, double precision) to authenticated;
grant execute on function public.admin_upsert_room(uuid, uuid, uuid, text, text, double precision, double precision, double precision, double precision, double precision, double precision, double precision, double precision, text, jsonb, text, numeric, integer, integer) to authenticated;
grant execute on function public.admin_assign_room_users(uuid, uuid[], uuid[]) to authenticated;
grant execute on function public.admin_record_room_fingerprint(uuid, jsonb, text) to authenticated;
grant execute on function public.admin_upsert_room_ap(uuid, uuid, uuid, text, text, double precision, double precision, boolean) to authenticated;
grant execute on function public.start_room_session(uuid, uuid) to authenticated;
grant execute on function public.submit_room_presence_probe(uuid, uuid, text, text, numeric, double precision, double precision, double precision, jsonb, text, text) to authenticated;
grant execute on function public.get_session_detection_roster(uuid) to authenticated;
grant execute on function public.finalize_room_session(uuid, uuid[], uuid[]) to authenticated;

-- Update create_course to optionally bind a managed room_id while preserving existing signature behavior
drop function if exists public.create_course(text, text, uuid, uuid, uuid, text, text, text);
create or replace function public.create_course(
  p_code text,
  p_title text,
  p_department_id uuid,
  p_semester_id uuid,
  p_term_id uuid,
  p_section text,
  p_room text,
  p_schedule text,
  p_room_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
  v_course public.courses%rowtype;
  v_room_label text;
begin
  select * into v_user from public.users where id = auth.uid() and status = 'active';
  if not found or v_user.role <> 'teacher' then
    raise exception 'Teacher access is required.';
  end if;
  if not exists (select 1 from public.departments where id = p_department_id) then
    raise exception 'Department not found.';
  end if;
  if not exists (select 1 from public.semesters where id = p_semester_id) then
    raise exception 'Semester not found.';
  end if;
  if not exists (select 1 from public.academic_terms where id = p_term_id) then
    raise exception 'Term not found.';
  end if;

  v_room_label := coalesce(p_room, '');
  if p_room_id is not null then
    select code into v_room_label from public.rooms where id = p_room_id;
    v_room_label := coalesce(v_room_label, p_room, '');
  end if;

  insert into public.courses (
    teacher_id, code, title, department_id, semester_id, term_id,
    section, room, room_id, schedule
  )
  values (
    auth.uid(), trim(p_code), trim(p_title), p_department_id, p_semester_id,
    p_term_id, coalesce(nullif(trim(p_section), ''), 'A'),
    v_room_label, p_room_id, coalesce(p_schedule, '')
  )
  returning * into v_course;

  insert into public.course_enrollments (course_id, student_id)
  select v_course.id, u.id
  from public.users u
  where u.role = 'student'
    and u.status = 'active'
    and u.department_id = p_department_id
    and u.current_semester_id = p_semester_id
  on conflict (course_id, student_id) do nothing;

  perform public.log_audit(
    'course_created',
    jsonb_build_object('course_id', v_course.id, 'code', v_course.code, 'room_id', p_room_id)
  );

  return public.course_json(v_course.id);
end;
$$;

create or replace function public.admin_delete_building(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  delete from public.buildings where id = p_id;
  perform public.log_audit('building_deleted', jsonb_build_object('building_id', p_id));
end;
$$;

create or replace function public.admin_delete_floor(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  delete from public.floors where id = p_id;
  perform public.log_audit('floor_deleted', jsonb_build_object('floor_id', p_id));
end;
$$;

create or replace function public.admin_delete_room(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  delete from public.rooms where id = p_id;
  perform public.log_audit('room_deleted', jsonb_build_object('room_id', p_id));
end;
$$;

grant execute on function public.create_course(text, text, uuid, uuid, uuid, text, text, text, uuid) to authenticated;
grant execute on function public.admin_delete_building(uuid) to authenticated;
grant execute on function public.admin_delete_floor(uuid) to authenticated;
grant execute on function public.admin_delete_room(uuid) to authenticated;
