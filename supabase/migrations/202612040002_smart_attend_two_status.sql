-- Smart Attend - Two-status (Present/Absent only), Google Maps building metadata,
-- floor corridors, room overlap prevention, and pre-session room detection RPCs.
-- Preserves all existing tables and safely migrates any legacy 'late'/'partial' rows.

-- ---------------------------------------------------------------------------
-- 1. Building address/place metadata and Floor corridors
-- ---------------------------------------------------------------------------
alter table public.buildings
  add column if not exists address text not null default '',
  add column if not exists place_id text not null default '';

alter table public.floors
  add column if not exists corridors jsonb not null default '[]'::jsonb;

-- ---------------------------------------------------------------------------
-- 2. Safely migrate attendance_records to Present / Absent only
-- ---------------------------------------------------------------------------
do $$
declare
  v_late_migrated integer := 0;
  v_partial_migrated integer := 0;
begin
  update public.attendance_records
  set status = 'present',
      override_reason = case
        when coalesce(override_reason, '') = '' then 'Migrated from legacy late status'
        else override_reason || ' (migrated from late)'
      end
  where status = 'late';
  get diagnostics v_late_migrated = row_count;

  update public.attendance_records
  set status = 'absent',
      override_reason = case
        when coalesce(override_reason, '') = '' then 'Migrated from legacy partial status'
        else override_reason || ' (migrated from partial)'
      end
  where status = 'partial';
  get diagnostics v_partial_migrated = row_count;

  if v_late_migrated > 0 or v_partial_migrated > 0 then
    insert into public.audit_logs(actor_id, action, details)
    values (
      null,
      'two_status_migration',
      jsonb_build_object(
        'late_to_present', v_late_migrated,
        'partial_to_absent', v_partial_migrated
      )
    );
  end if;
end $$;

alter table public.attendance_records
  drop constraint if exists attendance_records_status_check;

alter table public.attendance_records
  add constraint attendance_records_status_check
  check (status in ('present', 'absent'));

-- ---------------------------------------------------------------------------
-- 3. Updated Building, Floor (corridors), and Overlap-Safe Room RPCs
-- ---------------------------------------------------------------------------
drop function if exists public.admin_upsert_building(uuid, text, text, double precision, double precision, double precision);
create or replace function public.admin_upsert_building(
  p_id uuid default null,
  p_name text default '',
  p_code text default '',
  p_latitude double precision default 0,
  p_longitude double precision default 0,
  p_geofence_radius_m double precision default 120,
  p_address text default '',
  p_place_id text default ''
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
    insert into public.buildings (name, code, latitude, longitude, geofence_radius_m, address, place_id)
    values (
      trim(p_name),
      upper(trim(p_code)),
      p_latitude,
      p_longitude,
      greatest(p_geofence_radius_m, 10),
      coalesce(trim(p_address), ''),
      coalesce(trim(p_place_id), '')
    )
    returning * into v_row;
  else
    update public.buildings
    set name = trim(p_name),
        code = upper(trim(p_code)),
        latitude = p_latitude,
        longitude = p_longitude,
        geofence_radius_m = greatest(p_geofence_radius_m, 10),
        address = coalesce(trim(p_address), address),
        place_id = coalesce(trim(p_place_id), place_id)
    where id = p_id
    returning * into v_row;
  end if;

  perform public.log_audit(
    'building_saved',
    jsonb_build_object('building_id', v_row.id, 'code', v_row.code)
  );
  return to_jsonb(v_row);
end;
$$;

drop function if exists public.admin_upsert_floor(uuid, uuid, integer, text, double precision, double precision, double precision);
create or replace function public.admin_upsert_floor(
  p_id uuid default null,
  p_building_id uuid default null,
  p_floor_number integer default 1,
  p_name text default '',
  p_width_m double precision default 40,
  p_length_m double precision default 30,
  p_elevation_m double precision default 0,
  p_corridors jsonb default '[]'::jsonb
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
    insert into public.floors (building_id, floor_number, name, width_m, length_m, elevation_m, corridors)
    values (
      p_building_id,
      p_floor_number,
      coalesce(nullif(trim(p_name), ''), 'Floor ' || p_floor_number),
      greatest(p_width_m, 5),
      greatest(p_length_m, 5),
      p_elevation_m,
      coalesce(p_corridors, '[]'::jsonb)
    )
    returning * into v_row;
  else
    update public.floors
    set floor_number = p_floor_number,
        name = coalesce(nullif(trim(p_name), ''), 'Floor ' || p_floor_number),
        width_m = greatest(p_width_m, 5),
        length_m = greatest(p_length_m, 5),
        elevation_m = p_elevation_m,
        corridors = coalesce(p_corridors, corridors)
    where id = p_id
    returning * into v_row;
  end if;

  perform public.log_audit(
    'floor_saved',
    jsonb_build_object('floor_id', v_row.id, 'building_id', v_row.building_id)
  );
  return to_jsonb(v_row);
end;
$$;

-- Overlap-safe room upsert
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
  p_late_after_minutes integer default 0,
  p_attendance_threshold integer default 75
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.rooms%rowtype;
  v_floor public.floors%rowtype;
  v_conflict_code text;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  if p_building_id is null or p_floor_id is null then
    raise exception 'Building and floor are required.';
  end if;
  if coalesce(trim(p_code), '') = '' or coalesce(trim(p_name), '') = '' then
    raise exception 'Room number/code and name are required.';
  end if;

  select * into v_floor from public.floors where id = p_floor_id and building_id = p_building_id;
  if not found then
    raise exception 'Selected floor does not belong to the selected building.';
  end if;

  if p_width_m <= 0 or p_length_m <= 0 or p_height_m <= 0 then
    raise exception 'Room length, width, and height must be positive numbers.';
  end if;

  if p_origin_x_m < 0 or p_origin_y_m < 0
     or (p_origin_x_m + p_width_m) > v_floor.width_m + 0.01
     or (p_origin_y_m + p_length_m) > v_floor.length_m + 0.01 then
    raise exception 'Room boundary exceeds the floor dimensions (%m x %m).', v_floor.width_m, v_floor.length_m;
  end if;

  select r.code into v_conflict_code
  from public.rooms r
  where r.floor_id = p_floor_id
    and (p_id is null or r.id <> p_id)
    and p_origin_x_m < (r.origin_x_m + r.width_m - 0.05)
    and (p_origin_x_m + p_width_m) > (r.origin_x_m + 0.05)
    and p_origin_y_m < (r.origin_y_m + r.length_m - 0.05)
    and (p_origin_y_m + p_length_m) > (r.origin_y_m + 0.05)
  limit 1;

  if v_conflict_code is not null then
    raise exception 'Room boundary overlaps with existing Room %.', v_conflict_code;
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
      p_center_lat, p_center_lon, p_width_m, p_length_m,
      p_height_m, p_origin_x_m, p_origin_y_m, p_rotation_deg,
      coalesce(p_boundary_type, 'rectangle'), coalesce(p_boundary_points, '[]'::jsonb),
      coalesce(p_positioning_mode, 'auto'), p_min_confidence_score,
      0, p_attendance_threshold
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
        width_m = p_width_m,
        length_m = p_length_m,
        height_m = p_height_m,
        origin_x_m = p_origin_x_m,
        origin_y_m = p_origin_y_m,
        rotation_deg = p_rotation_deg,
        boundary_type = coalesce(p_boundary_type, 'rectangle'),
        boundary_points = coalesce(p_boundary_points, '[]'::jsonb),
        positioning_mode = coalesce(p_positioning_mode, 'auto'),
        min_confidence_score = p_min_confidence_score,
        late_after_minutes = 0,
        attendance_threshold = p_attendance_threshold
    where id = p_id
    returning * into v_row;
  end if;

  perform public.log_audit('room_saved', jsonb_build_object('room_id', v_row.id, 'code', v_row.code));
  return to_jsonb(v_row);
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Two-Status Session, Roster, Summary & Sheet RPCs (Present & Absent only)
-- ---------------------------------------------------------------------------
create or replace function public.session_json(p_session_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select to_jsonb(s) || jsonb_build_object(
    'courses', jsonb_build_object('code', c.code, 'title', c.title, 'room', coalesce(r.code, c.room)),
    'present_count', (
      select count(*) from public.attendance_records a
      where a.session_id = s.id and a.status = 'present'
    ),
    'absent_count', greatest(
      (select count(*) from public.course_enrollments e where e.course_id = s.course_id)
      - (select count(*) from public.attendance_records a where a.session_id = s.id and a.status = 'present'),
      0
    ),
    'enrolled_count', (
      select count(*) from public.course_enrollments e where e.course_id = s.course_id
    )
  )
  from public.class_sessions s
  join public.courses c on c.id = s.course_id
  left join public.rooms r on r.id = s.room_id
  where s.id = p_session_id;
$$;

create or replace function public.manual_attendance(
  p_session_id uuid,
  p_student_id uuid,
  p_status text,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
begin
  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_session.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this session.';
  end if;
  if p_status not in ('present', 'absent') then
    raise exception 'Attendance status must be present or absent.';
  end if;
  if not exists (
    select 1 from public.course_enrollments
    where course_id = v_session.course_id and student_id = p_student_id
  ) then
    raise exception 'Student is not enrolled in this course.';
  end if;

  insert into public.attendance_records (
    session_id, student_id, status, marked_at, method, is_manual, override_reason
  )
  values (p_session_id, p_student_id, p_status, now(), 'manual', true, coalesce(p_reason, ''))
  on conflict (session_id, student_id) do update set
    status = excluded.status,
    marked_at = excluded.marked_at,
    method = 'manual',
    is_manual = true,
    override_reason = excluded.override_reason,
    rssi = null,
    device_id = null,
    client_request_id = null;

  perform public.log_audit(
    'manual_attendance',
    jsonb_build_object(
      'session_id', p_session_id,
      'student_id', p_student_id,
      'status', p_status,
      'reason', coalesce(p_reason, '')
    )
  );
end;
$$;

create or replace function public.roll_call(
  p_session_id uuid,
  p_default_status text,
  p_exceptions jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_student record;
  v_status text;
begin
  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_session.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this session.';
  end if;
  if p_default_status not in ('present', 'absent') then
    raise exception 'Attendance status must be present or absent.';
  end if;

  for v_student in
    select student_id from public.course_enrollments where course_id = v_session.course_id
  loop
    v_status := coalesce(p_exceptions->>v_student.student_id::text, p_default_status);
    if v_status not in ('present', 'absent') then
      raise exception 'Invalid status for student %.', v_student.student_id;
    end if;
    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, is_manual, override_reason
    )
    values (p_session_id, v_student.student_id, v_status, now(), 'roll_call', true, 'Roll call')
    on conflict (session_id, student_id) do update set
      status = excluded.status,
      marked_at = excluded.marked_at,
      method = 'roll_call',
      is_manual = true,
      override_reason = excluded.override_reason,
      rssi = null,
      device_id = null,
      client_request_id = null;
  end loop;

  perform public.log_audit(
    'roll_call',
    jsonb_build_object('session_id', p_session_id, 'default_status', p_default_status)
  );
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

  -- Strict room isolation: probe must target the active session's room when set
  if v_session.room_id is not null and p_room_id is not null and v_session.room_id <> p_room_id then
    v_verified_state := 'undetected';
    v_message := 'Detected in a different room; not inside selected classroom.';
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

  if v_verified_state is null then
    if p_positioning_method in ('wifi_rtt', 'wifi_fingerprint')
       and p_confidence_score >= coalesce(v_settings.min_confidence_score, 0.65)
       and p_presence_state = 'detected' then
      v_verified_state := 'detected';
      v_message := 'Detected inside selected classroom. Awaiting teacher confirmation.';
    elsif p_presence_state = 'undetected' then
      v_verified_state := 'undetected';
      v_message := 'Outside selected classroom boundary.';
    else
      v_verified_state := 'uncertain';
      v_message := 'Room location unknown or uncertain. Marked for teacher review.';
    end if;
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
    'status', case when v_verified_state = 'detected' then 'present' else 'absent' end,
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
    'presence_state', coalesce(d.presence_state, 'offline'),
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
    count(*) filter (where d.presence_state = 'detected'),
    count(*) filter (where d.presence_state = 'uncertain'),
    count(*) filter (where d.presence_state = 'undetected'),
    count(*) filter (where d.id is null or d.presence_state = 'offline')
  into v_detected, v_uncertain, v_undetected, v_offline
  from public.course_enrollments e
  left join public.session_device_detections d
    on d.session_id = p_session_id and d.student_id = e.student_id
  where e.course_id = v_session.course_id;

  select count(*) filter (where a.status = 'present')
  into v_present
  from public.attendance_records a
  where a.session_id = p_session_id;

  v_absent := greatest(
    (select count(*) from public.course_enrollments where course_id = v_session.course_id)
      - v_present,
    0
  );

  return jsonb_build_object(
    'session', public.session_json(p_session_id),
    'entries', v_entries,
    'present_count', v_present,
    'absent_count', v_absent,
    'detected_count', v_detected,
    'uncertain_count', v_uncertain,
    'undetected_count', v_undetected,
    'offline_count', v_offline
  );
end;
$$;

drop function if exists public.finalize_room_session(uuid, uuid[], uuid[]);
create or replace function public.finalize_room_session(
  p_session_id uuid,
  p_confirmed_student_ids uuid[] default null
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
    if exists (
      select 1 from public.attendance_records
      where session_id = p_session_id and student_id = v_student.student_id and is_manual = true
    ) then
      continue;
    end if;

    if p_confirmed_student_ids is not null and v_student.student_id = any(p_confirmed_student_ids) then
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
    set teacher_decision = case when v_status = 'present' then 'confirmed' else 'rejected' end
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

create or replace function public.get_student_course_summary(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_settings public.settings%rowtype;
  v_total integer := 0;
  v_present integer := 0;
  v_sessions jsonb := '[]'::jsonb;
  v_session record;
  v_status text;
  v_percentage numeric := 0;
begin
  if not public.is_enrolled_in_course(p_course_id) then
    raise exception 'You are not enrolled in this course.';
  end if;

  select * into v_settings from public.settings where id = 1;

  for v_session in
    select * from public.class_sessions
    where course_id = p_course_id and status = 'closed'
    order by starts_at
  loop
    v_total := v_total + 1;
    select status into v_status from public.attendance_records
    where session_id = v_session.id and student_id = auth.uid();
    if v_status = 'present' then v_present := v_present + 1; end if;
    v_sessions := v_sessions || jsonb_build_array(jsonb_build_object(
      'session_id', v_session.id,
      'starts_at', v_session.starts_at,
      'status', coalesce(v_status, 'absent')
    ));
  end loop;

  if v_total > 0 then
    v_percentage := (v_present::numeric / v_total) * 100;
  end if;

  return jsonb_build_object(
    'course', public.course_json(p_course_id),
    'total_sessions', v_total,
    'present_count', v_present,
    'absent_count', greatest(v_total - v_present, 0),
    'percentage', round(v_percentage, 2),
    'threshold', coalesce(v_settings.attendance_threshold, 75),
    'sessions', v_sessions
  );
end;
$$;

create or replace function public.get_attendance_sheet(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_settings public.settings%rowtype;
  v_sessions jsonb := '[]'::jsonb;
  v_rows jsonb := '[]'::jsonb;
  v_session record;
  v_student record;
  v_status text;
  v_statuses jsonb;
  v_present integer;
  v_absent integer;
  v_total integer;
  v_percentage numeric;
begin
  if not public.is_admin() and not public.is_course_teacher(p_course_id) then
    raise exception 'You do not own this course.';
  end if;

  select * into v_settings from public.settings where id = 1;

  for v_session in
    select * from public.class_sessions
    where course_id = p_course_id and status = 'closed'
    order by starts_at
  loop
    v_sessions := v_sessions || jsonb_build_array(jsonb_build_object(
      'id', v_session.id,
      'starts_at', v_session.starts_at,
      'status', v_session.status,
      'short_id', v_session.short_id
    ));
  end loop;

  v_total := jsonb_array_length(v_sessions);

  for v_student in
    select u.id, u.student_id, u.full_name
    from public.course_enrollments e
    join public.users u on u.id = e.student_id
    where e.course_id = p_course_id
    order by u.student_id
  loop
    v_statuses := '{}'::jsonb;
    v_present := 0;

    for v_session in
      select id from public.class_sessions
      where course_id = p_course_id and status = 'closed'
      order by starts_at
    loop
      select status into v_status from public.attendance_records
      where session_id = v_session.id and student_id = v_student.id;
      v_statuses := v_statuses || jsonb_build_object(
        v_session.id::text,
        case when v_status = 'present' then 'present' else 'absent' end
      );
      if v_status = 'present' then v_present := v_present + 1; end if;
    end loop;

    v_absent := greatest(v_total - v_present, 0);
    v_percentage := case when v_total = 0 then 0
      else round((v_present::numeric / v_total) * 100, 2)
    end;

    v_rows := v_rows || jsonb_build_array(jsonb_build_object(
      'student_id', v_student.id,
      'student_code', v_student.student_id,
      'full_name', v_student.full_name,
      'statuses', v_statuses,
      'present_count', v_present,
      'absent_count', v_absent,
      'percentage', v_percentage,
      'at_risk', v_percentage < coalesce(v_settings.attendance_threshold, 75)
    ));
  end loop;

  return jsonb_build_object(
    'course', public.course_json(p_course_id),
    'sessions', v_sessions,
    'rows', v_rows,
    'threshold', coalesce(v_settings.attendance_threshold, 75)
  );
end;
$$;

grant execute on function public.admin_upsert_building(uuid, text, text, double precision, double precision, double precision, text, text) to authenticated;
grant execute on function public.admin_upsert_floor(uuid, uuid, integer, text, double precision, double precision, double precision, jsonb) to authenticated;
grant execute on function public.finalize_room_session(uuid, uuid[]) to authenticated;
