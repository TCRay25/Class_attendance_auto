-- GSTU Smart Attendance - initial schema, RLS and RPC contract.
-- Run with: supabase db push (or paste into the Supabase SQL editor).

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------------------
-- Core reference data
-- ---------------------------------------------------------------------------
create table if not exists public.departments (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.semesters (
  id uuid primary key default gen_random_uuid(),
  number integer not null unique check (number between 1 and 12),
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.academic_terms (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  starts_on date,
  ends_on date,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.settings (
  id integer primary key check (id = 1),
  attendance_threshold integer not null default 75 check (attendance_threshold between 0 and 100),
  late_after_minutes integer not null default 10 check (late_after_minutes >= 0),
  token_ttl_seconds integer not null default 30 check (token_ttl_seconds between 10 and 300),
  offline_grace_seconds integer not null default 300 check (offline_grace_seconds >= 0),
  rssi_threshold integer not null default -70,
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- People, courses, sessions and attendance
-- ---------------------------------------------------------------------------
create table if not exists public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'student' check (role in ('admin', 'teacher', 'student')),
  status text not null default 'pending' check (status in ('pending', 'active', 'suspended', 'rejected')),
  full_name text not null,
  full_name_bn text not null default '',
  student_id text unique,
  teacher_id text unique,
  department_id uuid references public.departments(id),
  current_semester_id uuid references public.semesters(id),
  session_label text not null default '',
  email text not null default '',
  phone text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists users_department_idx on public.users(department_id);
create index if not exists users_status_idx on public.users(status);

create table if not exists public.valid_student_ids (
  id uuid primary key default gen_random_uuid(),
  student_id text not null unique,
  full_name text not null default '',
  department_id uuid not null references public.departments(id),
  semester_id uuid not null references public.semesters(id),
  session_label text not null default '',
  import_batch_id uuid,
  created_at timestamptz not null default now()
);

create table if not exists public.csv_import_batches (
  id uuid primary key default gen_random_uuid(),
  department_id uuid references public.departments(id),
  semester_id uuid references public.semesters(id),
  created_by uuid references public.users(id),
  total_rows integer not null default 0,
  inserted_count integer not null default 0,
  updated_count integer not null default 0,
  skipped_count integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.users(id) on delete cascade,
  fingerprint_hash text not null,
  platform text not null default 'unknown',
  model text not null default 'Unknown device',
  os_version text not null default 'Unknown OS',
  device_secret text not null,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'revoked')),
  approved_by uuid references public.users(id),
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.device_change_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  device_id uuid not null references public.devices(id) on delete cascade,
  fingerprint_hash text not null,
  platform text not null default 'unknown',
  model text not null default 'Unknown device',
  os_version text not null default 'Unknown OS',
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'revoked')),
  requested_at timestamptz not null default now(),
  reviewed_by uuid references public.users(id),
  reviewed_at timestamptz
);

create index if not exists device_requests_status_idx on public.device_change_requests(status, requested_at desc);

create table if not exists public.courses (
  id uuid primary key default gen_random_uuid(),
  teacher_id uuid not null references public.users(id),
  code text not null,
  title text not null,
  department_id uuid not null references public.departments(id),
  semester_id uuid not null references public.semesters(id),
  term_id uuid not null references public.academic_terms(id),
  section text not null default 'A',
  room text not null default '',
  schedule text not null default '',
  is_active boolean not null default true,
  student_count integer not null default 0,
  created_at timestamptz not null default now(),
  unique (code, section, term_id)
);

create index if not exists courses_teacher_idx on public.courses(teacher_id);
create index if not exists courses_department_semester_idx on public.courses(department_id, semester_id);

create table if not exists public.course_enrollments (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  student_id uuid not null references public.users(id) on delete cascade,
  enrolled_at timestamptz not null default now(),
  unique (course_id, student_id)
);

create index if not exists enrollments_student_idx on public.course_enrollments(student_id);

create table if not exists public.class_sessions (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  teacher_id uuid not null references public.users(id),
  short_id integer not null check (short_id between 0 and 16777215),
  session_secret text not null,
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  closed_at timestamptz,
  status text not null default 'open' check (status in ('open', 'closed')),
  token_ttl_seconds integer not null default 30,
  late_after_minutes integer not null default 10,
  rssi_threshold integer not null default -70,
  created_at timestamptz not null default now()
);

create index if not exists sessions_course_idx on public.class_sessions(course_id, starts_at desc);
create index if not exists sessions_open_idx on public.class_sessions(course_id) where status = 'open';

create table if not exists public.attendance_records (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.class_sessions(id) on delete cascade,
  student_id uuid not null references public.users(id) on delete cascade,
  status text not null check (status in ('present', 'late', 'absent', 'partial')),
  marked_at timestamptz not null default now(),
  method text not null default 'ble' check (method in ('ble', 'manual', 'roll_call')),
  rssi integer,
  device_id uuid references public.devices(id),
  is_manual boolean not null default false,
  override_reason text not null default '',
  client_request_id text,
  created_at timestamptz not null default now(),
  unique (session_id, student_id),
  unique (client_request_id)
);

create index if not exists attendance_student_idx on public.attendance_records(student_id, marked_at desc);
create index if not exists attendance_session_idx on public.attendance_records(session_id);

create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references public.users(id),
  action text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists audit_created_idx on public.audit_logs(created_at desc);

create table if not exists public.promotion_batches (
  id uuid primary key default gen_random_uuid(),
  department_id uuid not null references public.departments(id),
  from_semester_id uuid not null references public.semesters(id),
  to_semester_id uuid not null references public.semesters(id),
  promoted_count integer not null default 0,
  created_by uuid references public.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.promotion_items (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.promotion_batches(id) on delete cascade,
  user_id uuid not null references public.users(id),
  from_semester_id uuid not null references public.semesters(id),
  to_semester_id uuid not null references public.semesters(id),
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Small helpers used by policies and RPCs
-- ---------------------------------------------------------------------------
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.users
    where id = auth.uid() and role = 'admin' and status = 'active'
  );
$$;

create or replace function public.is_course_teacher(p_course_id uuid, p_user_id uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.courses
    where id = p_course_id and teacher_id = p_user_id
  );
$$;

create or replace function public.is_enrolled_in_course(p_course_id uuid, p_user_id uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.course_enrollments
    where course_id = p_course_id and student_id = p_user_id
  );
$$;

create or replace function public.is_session_teacher(p_session_id uuid, p_user_id uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.class_sessions
    where id = p_session_id and teacher_id = p_user_id
  );
$$;

create or replace function public.log_audit(p_action text, p_details jsonb default '{}'::jsonb)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.audit_logs(actor_id, action, details)
  values (auth.uid(), p_action, p_details);
$$;

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists users_touch_updated_at on public.users;
create trigger users_touch_updated_at
before update on public.users
for each row execute function public.touch_updated_at();

drop trigger if exists devices_touch_updated_at on public.devices;
create trigger devices_touch_updated_at
before update on public.devices
for each row execute function public.touch_updated_at();

-- Keep courses.student_count in sync with enrollment snapshots.
create or replace function public.sync_course_student_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    update public.courses set student_count = student_count + 1 where id = new.course_id;
    return new;
  elsif tg_op = 'DELETE' then
    update public.courses set student_count = greatest(student_count - 1, 0) where id = old.course_id;
    return old;
  end if;
  return null;
end;
$$;

drop trigger if exists enrollments_sync_count on public.course_enrollments;
create trigger enrollments_sync_count
after insert or delete on public.course_enrollments
for each row execute function public.sync_course_student_count();

-- ---------------------------------------------------------------------------
-- Profile bootstrap for auth.users rows
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.users (id, role, status, full_name, email)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data->>'role', ''), 'student'),
    'pending',
    coalesce(nullif(new.raw_user_meta_data->>'full_name', ''), split_part(new.email, '@', 1)),
    coalesce(new.email, '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- BLE token generation. This must match lib/core/token_codec.dart exactly.
-- ---------------------------------------------------------------------------
create or replace function public.make_ble_token(p_secret text, p_short_id integer, p_step bigint)
returns text
language plpgsql
immutable
as $$
declare
  v_payload bytea;
  v_digest bytea;
  v_token bytea;
  v_encoded text;
begin
  v_payload := decode(
    lpad(to_hex(167), 2, '0') ||
    lpad(to_hex(p_short_id), 6, '0') ||
    lpad(to_hex(p_step), 8, '0'),
    'hex'
  );
  v_digest := extensions.hmac(v_payload, decode(p_secret, 'hex'), 'sha256');
  v_token := v_payload || substring(v_digest from 1 for 8);
  v_encoded := encode(v_token, 'base64');
  return replace(replace(replace(v_encoded, '+', '-'), '/', '_'), '=', '');
end;
$$;

create or replace function public.base64url_decode(p_value text)
returns bytea
language plpgsql
immutable
as $$
declare
  v text := replace(replace(p_value, '-', '+'), '_', '/');
begin
  while length(v) % 4 <> 0 loop
    v := v || '=';
  end loop;
  return decode(v, 'base64');
end;
$$;

-- ---------------------------------------------------------------------------
-- JSON projections used by the Flutter models
-- ---------------------------------------------------------------------------
create or replace function public.course_json(p_course_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select to_jsonb(c) || jsonb_build_object(
    'departments', jsonb_build_object('name', d.name),
    'semesters', jsonb_build_object('name', s.name),
    'academic_terms', jsonb_build_object('name', t.name),
    'users', jsonb_build_object('full_name', u.full_name)
  )
  from public.courses c
  left join public.departments d on d.id = c.department_id
  left join public.semesters s on s.id = c.semester_id
  left join public.academic_terms t on t.id = c.term_id
  left join public.users u on u.id = c.teacher_id
  where c.id = p_course_id;
$$;

create or replace function public.session_json(p_session_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select to_jsonb(s) || jsonb_build_object(
    'courses', jsonb_build_object('code', c.code, 'title', c.title),
    'present_count', (
      select count(*) from public.attendance_records a
      where a.session_id = s.id and a.status = 'present'
    ),
    'late_count', (
      select count(*) from public.attendance_records a
      where a.session_id = s.id and a.status = 'late'
    ),
    'absent_count', greatest(
      (select count(*) from public.course_enrollments e where e.course_id = s.course_id)
      - (select count(*) from public.attendance_records a where a.session_id = s.id and a.status in ('present', 'late')),
      0
    ),
    'enrolled_count', (
      select count(*) from public.course_enrollments e where e.course_id = s.course_id
    )
  )
  from public.class_sessions s
  join public.courses c on c.id = s.course_id
  where s.id = p_session_id;
$$;

-- ---------------------------------------------------------------------------
-- Registration and profile
-- ---------------------------------------------------------------------------
create or replace function public.get_my_profile()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_profile jsonb;
begin
  if auth.uid() is null then
    return null;
  end if;

  select to_jsonb(u) || jsonb_build_object(
    'departments', case when d.id is null then '{}'::jsonb else jsonb_build_object('name', d.name) end,
    'semesters', case when s.id is null then '{}'::jsonb else jsonb_build_object('name', s.name) end,
    'devices', case when dv.id is null then '{}'::jsonb else jsonb_build_object('status', dv.status) end
  )
  into v_profile
  from public.users u
  left join public.departments d on d.id = u.department_id
  left join public.semesters s on s.id = u.current_semester_id
  left join public.devices dv on dv.user_id = u.id
  where u.id = auth.uid();

  return v_profile;
end;
$$;

create or replace function public.register_student(
  p_full_name text,
  p_student_id text,
  p_department_id uuid,
  p_semester_id uuid,
  p_session_label text,
  p_contact_email text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_active boolean;
  v_status text;
  v_auth_email text;
  v_department_name text;
  v_semester_name text;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated.';
  end if;
  if coalesce(trim(p_student_id), '') = '' then
    raise exception 'Student ID is required.';
  end if;
  if not exists (select 1 from public.departments where id = p_department_id) then
    raise exception 'Department not found.';
  end if;
  if not exists (select 1 from public.semesters where id = p_semester_id) then
    raise exception 'Semester not found.';
  end if;
  if exists (
    select 1 from public.users
    where student_id = trim(p_student_id) and id <> auth.uid()
  ) then
    raise exception 'This student ID is already registered.';
  end if;

  select name into v_department_name from public.departments where id = p_department_id;
  select name into v_semester_name from public.semesters where id = p_semester_id;
  select email into v_auth_email from auth.users where id = auth.uid();
  v_active := exists (
    select 1 from public.valid_student_ids where student_id = trim(p_student_id)
  );
  v_status := case when v_active then 'active' else 'pending' end;

  insert into public.users (
    id, role, status, full_name, student_id, department_id,
    current_semester_id, session_label, email
  )
  values (
    auth.uid(), 'student', v_status, trim(p_full_name), trim(p_student_id),
    p_department_id, p_semester_id, coalesce(p_session_label, ''),
    coalesce(nullif(trim(p_contact_email), ''), v_auth_email, '')
  )
  on conflict (id) do update set
    role = 'student',
    status = excluded.status,
    full_name = excluded.full_name,
    student_id = excluded.student_id,
    department_id = excluded.department_id,
    current_semester_id = excluded.current_semester_id,
    session_label = excluded.session_label,
    email = excluded.email;

  if v_active then
    insert into public.course_enrollments (course_id, student_id)
    select c.id, auth.uid()
    from public.courses c
    where c.department_id = p_department_id
      and c.semester_id = p_semester_id
      and c.is_active
    on conflict (course_id, student_id) do nothing;
  end if;

  perform public.log_audit(
    'student_registered',
    jsonb_build_object(
      'student_id', trim(p_student_id),
      'status', v_status,
      'department', v_department_name,
      'semester', v_semester_name
    )
  );

  return jsonb_build_object(
    'status', v_status,
    'message', case when v_active
      then 'Account created and matched with a valid student ID.'
      else 'Account created. An admin must approve it before sign-in.'
    end
  );
end;
$$;

create or replace function public.register_teacher(
  p_full_name text,
  p_teacher_id text,
  p_department_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated.';
  end if;
  if coalesce(trim(p_teacher_id), '') = '' then
    raise exception 'Teacher ID is required.';
  end if;
  if not exists (select 1 from public.departments where id = p_department_id) then
    raise exception 'Department not found.';
  end if;
  if exists (
    select 1 from public.users
    where teacher_id = trim(p_teacher_id) and id <> auth.uid()
  ) then
    raise exception 'This teacher ID is already registered.';
  end if;

  select email into v_email from auth.users where id = auth.uid();

  insert into public.users (
    id, role, status, full_name, teacher_id, department_id, email
  )
  values (
    auth.uid(), 'teacher', 'pending', trim(p_full_name), trim(p_teacher_id),
    p_department_id, coalesce(v_email, '')
  )
  on conflict (id) do update set
    role = 'teacher',
    status = 'pending',
    full_name = excluded.full_name,
    teacher_id = excluded.teacher_id,
    department_id = excluded.department_id,
    email = excluded.email;

  perform public.log_audit(
    'teacher_registered',
    jsonb_build_object('teacher_id', trim(p_teacher_id), 'department_id', p_department_id)
  );

  return jsonb_build_object(
    'status', 'pending',
    'message', 'Teacher account created. An admin must approve it.'
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Device binding
-- ---------------------------------------------------------------------------
create or replace function public.bind_device(
  p_fingerprint_hash text,
  p_platform text,
  p_model text,
  p_os_version text,
  p_device_secret text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_device public.devices%rowtype;
  v_status text;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated.';
  end if;
  if coalesce(trim(p_device_secret), '') = '' then
    raise exception 'Device secret is required.';
  end if;

  select * into v_device from public.devices where user_id = auth.uid();

  if not found then
    insert into public.devices (
      user_id, fingerprint_hash, platform, model, os_version, device_secret, status
    )
    values (
      auth.uid(), p_fingerprint_hash, coalesce(p_platform, 'unknown'),
      coalesce(p_model, 'Unknown device'), coalesce(p_os_version, 'Unknown OS'),
      p_device_secret, 'approved'
    );
    v_status := 'approved';
    perform public.log_audit(
      'device_bound',
      jsonb_build_object('model', p_model, 'platform', p_platform)
    );
  elsif v_device.fingerprint_hash = p_fingerprint_hash then
    update public.devices
    set device_secret = p_device_secret,
        model = coalesce(p_model, model),
        os_version = coalesce(p_os_version, os_version),
        platform = coalesce(p_platform, platform),
        status = case when status = 'approved' then 'approved' else 'pending' end
    where id = v_device.id
    returning * into v_device;

    if v_device.status = 'approved' then
      v_status := 'approved';
    else
      v_status := 'pending';
      if not exists (
        select 1 from public.device_change_requests
        where device_id = v_device.id and status = 'pending'
      ) then
        insert into public.device_change_requests (
          user_id, device_id, fingerprint_hash, platform, model, os_version, status
        )
        values (
          auth.uid(), v_device.id, p_fingerprint_hash, coalesce(p_platform, 'unknown'),
          coalesce(p_model, 'Unknown device'), coalesce(p_os_version, 'Unknown OS'), 'pending'
        );
      end if;
    end if;
  else
    update public.devices
    set fingerprint_hash = p_fingerprint_hash,
        platform = coalesce(p_platform, 'unknown'),
        model = coalesce(p_model, 'Unknown device'),
        os_version = coalesce(p_os_version, 'Unknown OS'),
        device_secret = p_device_secret,
        status = 'pending'
    where id = v_device.id
    returning * into v_device;

    insert into public.device_change_requests (
      user_id, device_id, fingerprint_hash, platform, model, os_version, status
    )
    values (
      auth.uid(), v_device.id, p_fingerprint_hash, coalesce(p_platform, 'unknown'),
      coalesce(p_model, 'Unknown device'), coalesce(p_os_version, 'Unknown OS'), 'pending'
    );
    v_status := 'pending';
  end if;

  return jsonb_build_object('status', v_status);
end;
$$;

-- ---------------------------------------------------------------------------
-- Courses and sessions
-- ---------------------------------------------------------------------------
create or replace function public.create_course(
  p_code text,
  p_title text,
  p_department_id uuid,
  p_semester_id uuid,
  p_term_id uuid,
  p_section text,
  p_room text,
  p_schedule text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
  v_course public.courses%rowtype;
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

  insert into public.courses (
    teacher_id, code, title, department_id, semester_id, term_id,
    section, room, schedule
  )
  values (
    auth.uid(), trim(p_code), trim(p_title), p_department_id, p_semester_id,
    p_term_id, coalesce(nullif(trim(p_section), ''), 'A'),
    coalesce(p_room, ''), coalesce(p_schedule, '')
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
    jsonb_build_object('course_id', v_course.id, 'code', v_course.code)
  );

  return public.course_json(v_course.id);
end;
$$;

create or replace function public._close_session(p_session_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_course_id uuid;
begin
  select course_id into v_course_id from public.class_sessions where id = p_session_id;
  if v_course_id is null then
    return;
  end if;

  insert into public.attendance_records (
    session_id, student_id, status, method, marked_at
  )
  select p_session_id, e.student_id, 'absent', 'roll_call', now()
  from public.course_enrollments e
  where e.course_id = v_course_id
  on conflict (session_id, student_id) do nothing;

  update public.class_sessions
  set status = 'closed', closed_at = coalesce(closed_at, now())
  where id = p_session_id and status = 'open';
end;
$$;

create or replace function public.start_session(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_course public.courses%rowtype;
  v_session public.class_sessions%rowtype;
  v_settings public.settings%rowtype;
  v_bytes bytea;
  v_short integer;
  v_open record;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if v_course.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this course.';
  end if;

  select * into v_settings from public.settings where id = 1;
  if not found then
    v_settings := row(1, 75, 10, 30, 300, -70, now())::public.settings;
  end if;

  for v_open in
    select id from public.class_sessions
    where course_id = p_course_id and status = 'open'
  loop
    perform public._close_session(v_open.id);
  end loop;

  v_bytes := extensions.gen_random_bytes(3);
  v_short := (get_byte(v_bytes, 0)::integer << 16)
    | (get_byte(v_bytes, 1)::integer << 8)
    | get_byte(v_bytes, 2)::integer;

  insert into public.class_sessions (
    course_id, teacher_id, short_id, session_secret, starts_at, ends_at,
    status, token_ttl_seconds, late_after_minutes, rssi_threshold
  )
  values (
    p_course_id, v_course.teacher_id, v_short,
    encode(extensions.gen_random_bytes(32), 'hex'),
    now(), now() + interval '3 hours', 'open',
    v_settings.token_ttl_seconds, v_settings.late_after_minutes, v_settings.rssi_threshold
  )
  returning * into v_session;

  perform public.log_audit(
    'session_started',
    jsonb_build_object('session_id', v_session.id, 'course_id', p_course_id)
  );

  return public.session_json(v_session.id);
end;
$$;

create or replace function public.fetch_token_batch(p_session_id uuid, p_count integer default 120)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_step bigint;
  v_count integer := least(greatest(coalesce(p_count, 120), 1), 600);
  v_tokens jsonb;
begin
  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_session.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this session.';
  end if;
  if v_session.status <> 'open' then
    raise exception 'This session is closed.';
  end if;

  v_step := floor(extract(epoch from (now() - v_session.starts_at)) / v_session.token_ttl_seconds)::bigint;

  select jsonb_object_agg(
    (v_step + i)::text,
    public.make_ble_token(v_session.session_secret, v_session.short_id, v_step + i)
  )
  into v_tokens
  from generate_series(0, v_count - 1) as i;

  return jsonb_build_object(
    'session_id', v_session.id,
    'short_id', v_session.short_id,
    'generated_at', now(),
    'ttl_seconds', v_session.token_ttl_seconds,
    'tokens', coalesce(v_tokens, '{}'::jsonb)
  );
end;
$$;

create or replace function public.get_live_roster(p_session_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_entries jsonb;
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
    'rssi', a.rssi,
    'method', a.method
  ) order by u.student_id), '[]'::jsonb)
  into v_entries
  from public.course_enrollments e
  join public.users u on u.id = e.student_id
  left join public.attendance_records a
    on a.session_id = p_session_id and a.student_id = e.student_id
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
    'absent_count', v_absent
  );
end;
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
  if p_status not in ('present', 'late', 'absent', 'partial') then
    raise exception 'Invalid attendance status.';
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
  if p_default_status not in ('present', 'late', 'absent', 'partial') then
    raise exception 'Invalid attendance status.';
  end if;

  for v_student in
    select student_id from public.course_enrollments where course_id = v_session.course_id
  loop
    v_status := coalesce(p_exceptions->>v_student.student_id::text, p_default_status);
    if v_status not in ('present', 'late', 'absent', 'partial') then
      raise exception 'Invalid exception status for student %.', v_student.student_id;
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

create or replace function public.close_session(p_session_id uuid)
returns jsonb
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

  perform public._close_session(p_session_id);
  perform public.log_audit(
    'session_closed',
    jsonb_build_object('session_id', p_session_id)
  );
  return public.session_json(p_session_id);
end;
$$;

-- ---------------------------------------------------------------------------
-- Student check-in
-- ---------------------------------------------------------------------------
create or replace function public.mark_present_ble(
  p_session_id uuid,
  p_token text,
  p_rssi integer,
  p_device_signature text,
  p_client_request_id text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_settings public.settings%rowtype;
  v_device public.devices%rowtype;
  v_bytes bytea;
  v_short integer;
  v_step bigint;
  v_current_step bigint;
  v_grace_steps bigint;
  v_expected_token text;
  v_expected_signature text;
  v_existing public.attendance_records%rowtype;
  v_status text;
  v_message text;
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

  v_bytes := public.base64url_decode(p_token);
  if octet_length(v_bytes) <> 16 or get_byte(v_bytes, 0) <> 167 then
    raise exception 'Invalid attendance token.';
  end if;
  v_short := (get_byte(v_bytes, 1)::integer << 16)
    | (get_byte(v_bytes, 2)::integer << 8)
    | get_byte(v_bytes, 3)::integer;
  v_step := (get_byte(v_bytes, 4)::bigint << 24)
    | (get_byte(v_bytes, 5)::bigint << 16)
    | (get_byte(v_bytes, 6)::bigint << 8)
    | get_byte(v_bytes, 7)::bigint;

  if v_short <> v_session.short_id then
    raise exception 'Invalid attendance token.';
  end if;
  v_expected_token := public.make_ble_token(
    v_session.session_secret, v_session.short_id, v_step
  );
  if v_expected_token <> p_token then
    raise exception 'Token signature is invalid.';
  end if;

  select * into v_settings from public.settings where id = 1;
  if not found then
    v_settings := row(1, 75, 10, 30, 300, -70, now())::public.settings;
  end if;

  v_current_step := floor(
    extract(epoch from (now() - v_session.starts_at)) / v_session.token_ttl_seconds
  )::bigint;
  v_grace_steps := greatest(v_settings.offline_grace_seconds / v_session.token_ttl_seconds, 0);

  if v_step > v_current_step + 1 then
    raise exception 'Token is not active yet.';
  end if;
  if v_step < v_current_step - v_grace_steps then
    raise exception 'Token has expired. Scan the live signal again.';
  end if;

  if p_rssi < v_session.rssi_threshold then
    raise exception 'Signal is too weak. Move closer to the teacher.';
  end if;

  select * into v_device from public.devices
  where user_id = auth.uid() and status = 'approved';
  if not found then
    raise exception 'Device is not approved. Bind this phone first.';
  end if;

  v_expected_signature := encode(
    extensions.hmac(
      convert_to(
        p_session_id::text || ':' || p_token || ':' || coalesce(p_client_request_id, ''),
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

  select * into v_existing from public.attendance_records
  where session_id = p_session_id and student_id = auth.uid();
  if found then
    return jsonb_build_object(
      'status', v_existing.status,
      'message', 'Attendance is already recorded.',
      'duplicate', true
    );
  end if;

  if v_step * v_session.token_ttl_seconds > v_session.late_after_minutes * 60 then
    v_status := 'late';
    v_message := 'Marked late. You checked in after the grace period.';
  else
    v_status := 'present';
    v_message := 'Attendance recorded successfully.';
  end if;

  begin
    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, rssi, device_id,
      client_request_id
    )
    values (
      p_session_id, auth.uid(), v_status, now(), 'ble', p_rssi, v_device.id,
      p_client_request_id
    );
  exception when unique_violation then
    select * into v_existing from public.attendance_records
    where session_id = p_session_id and student_id = auth.uid();
    if found then
      return jsonb_build_object(
        'status', v_existing.status,
        'message', 'Attendance is already recorded.',
        'duplicate', true
      );
    end if;
    raise;
  end;

  return jsonb_build_object(
    'status', v_status,
    'message', v_message,
    'duplicate', false
  );
end;
$$;

create or replace function public.get_open_session(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_course public.courses%rowtype;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if v_course.teacher_id <> auth.uid()
    and not public.is_admin()
    and not public.is_enrolled_in_course(p_course_id) then
    raise exception 'You are not enrolled in this course.';
  end if;

  select * into v_session from public.class_sessions
  where course_id = p_course_id and status = 'open'
  order by starts_at desc
  limit 1;
  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'session', public.session_json(v_session.id),
    'course', public.course_json(p_course_id)
  );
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
  v_late integer := 0;
  v_partial integer := 0;
  v_sessions jsonb := '[]'::jsonb;
  v_session record;
  v_status text;
  v_percentage numeric := 0;
begin
  if not public.is_enrolled_in_course(p_course_id) then
    raise exception 'You are not enrolled in this course.';
  end if;

  select * into v_settings from public.settings where id = 1;
  if not found then
    v_settings := row(1, 75, 10, 30, 300, -70, now())::public.settings;
  end if;

  for v_session in
    select * from public.class_sessions
    where course_id = p_course_id and status = 'closed'
    order by starts_at
  loop
    v_total := v_total + 1;
    select status into v_status from public.attendance_records
    where session_id = v_session.id and student_id = auth.uid();
    if v_status = 'present' then v_present := v_present + 1; end if;
    if v_status = 'late' then v_late := v_late + 1; end if;
    if v_status = 'partial' then v_partial := v_partial + 1; end if;
    v_sessions := v_sessions || jsonb_build_array(jsonb_build_object(
      'session_id', v_session.id,
      'starts_at', v_session.starts_at,
      'status', coalesce(v_status, 'absent')
    ));
  end loop;

  if v_total > 0 then
    v_percentage := ((v_present + v_late + v_partial * 0.5) / v_total) * 100;
  end if;

  return jsonb_build_object(
    'course', public.course_json(p_course_id),
    'total_sessions', v_total,
    'present_count', v_present,
    'late_count', v_late,
    'absent_count', greatest(v_total - v_present - v_late - v_partial, 0),
    'percentage', round(v_percentage, 2),
    'threshold', v_settings.attendance_threshold,
    'sessions', v_sessions
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Teacher / admin attendance sheet
-- ---------------------------------------------------------------------------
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
  v_late integer;
  v_partial integer;
  v_absent integer;
  v_total integer;
  v_percentage numeric;
begin
  if not public.is_admin() and not public.is_course_teacher(p_course_id) then
    raise exception 'You do not own this course.';
  end if;

  select * into v_settings from public.settings where id = 1;
  if not found then
    v_settings := row(1, 75, 10, 30, 300, -70, now())::public.settings;
  end if;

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
    v_late := 0;
    v_partial := 0;

    for v_session in
      select id from public.class_sessions
      where course_id = p_course_id and status = 'closed'
      order by starts_at
    loop
      select status into v_status from public.attendance_records
      where session_id = v_session.id and student_id = v_student.id;
      v_statuses := v_statuses || jsonb_build_object(
        v_session.id::text,
        coalesce(v_status, 'absent')
      );
      if v_status = 'present' then v_present := v_present + 1; end if;
      if v_status = 'late' then v_late := v_late + 1; end if;
      if v_status = 'partial' then v_partial := v_partial + 1; end if;
    end loop;

    v_absent := greatest(v_total - v_present - v_late - v_partial, 0);
    v_percentage := case when v_total = 0 then 0
      else round(((v_present + v_late + v_partial * 0.5) / v_total) * 100, 2)
    end;

    v_rows := v_rows || jsonb_build_array(jsonb_build_object(
      'student_id', v_student.id,
      'student_code', v_student.student_id,
      'full_name', v_student.full_name,
      'statuses', v_statuses,
      'present_count', v_present,
      'late_count', v_late,
      'absent_count', v_absent,
      'percentage', v_percentage,
      'at_risk', v_percentage < v_settings.attendance_threshold
    ));
  end loop;

  return jsonb_build_object(
    'course', public.course_json(p_course_id),
    'sessions', v_sessions,
    'rows', v_rows,
    'threshold', v_settings.attendance_threshold
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Admin RPCs
-- ---------------------------------------------------------------------------
create or replace function public.admin_approve_user(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  select * into v_user from public.users where id = p_user_id;
  if not found then
    raise exception 'User not found.';
  end if;

  update public.users set status = 'active' where id = p_user_id;

  if v_user.role = 'student' then
    insert into public.course_enrollments (course_id, student_id)
    select c.id, p_user_id
    from public.courses c
    where c.department_id = v_user.department_id
      and c.semester_id = v_user.current_semester_id
      and c.is_active
    on conflict (course_id, student_id) do nothing;
  end if;

  perform public.log_audit(
    'user_approved',
    jsonb_build_object('user_id', p_user_id, 'role', v_user.role)
  );
end;
$$;

create or replace function public.admin_reject_user(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  select * into v_user from public.users where id = p_user_id;
  if not found then
    raise exception 'User not found.';
  end if;

  update public.users set status = 'rejected' where id = p_user_id;
  perform public.log_audit(
    'user_rejected',
    jsonb_build_object('user_id', p_user_id, 'role', v_user.role)
  );
end;
$$;

create or replace function public.admin_import_valid_ids(
  p_department_id uuid,
  p_semester_id uuid,
  p_rows jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_batch_id uuid;
  v_row jsonb;
  v_student_id text;
  v_full_name text;
  v_session_label text;
  v_inserted integer := 0;
  v_updated integer := 0;
  v_skipped integer := 0;
  v_errors text[] := '{}';
  v_pending_id uuid;
  v_total integer := 0;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  if not exists (select 1 from public.departments where id = p_department_id) then
    raise exception 'Department not found.';
  end if;
  if not exists (select 1 from public.semesters where id = p_semester_id) then
    raise exception 'Semester not found.';
  end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' then
    raise exception 'Rows must be a JSON array.';
  end if;

  insert into public.csv_import_batches (
    department_id, semester_id, created_by, total_rows
  )
  values (p_department_id, p_semester_id, auth.uid(), jsonb_array_length(p_rows))
  returning id into v_batch_id;

  for v_row in select * from jsonb_array_elements(p_rows)
  loop
    v_total := v_total + 1;
    v_student_id := trim(coalesce(v_row->>'student_id', ''));
    v_full_name := trim(coalesce(v_row->>'full_name', ''));
    v_session_label := trim(coalesce(v_row->>'session_label', ''));

    if v_student_id = '' then
      v_skipped := v_skipped + 1;
      v_errors := array_append(v_errors, 'Row ' || v_total || ': missing student ID.');
      continue;
    end if;

    if exists (select 1 from public.valid_student_ids where student_id = v_student_id) then
      update public.valid_student_ids
      set full_name = coalesce(nullif(v_full_name, ''), full_name),
          department_id = p_department_id,
          semester_id = p_semester_id,
          session_label = coalesce(nullif(v_session_label, ''), session_label),
          import_batch_id = v_batch_id
      where student_id = v_student_id;
      v_updated := v_updated + 1;
    else
      insert into public.valid_student_ids (
        student_id, full_name, department_id, semester_id, session_label, import_batch_id
      )
      values (
        v_student_id, v_full_name, p_department_id, p_semester_id,
        v_session_label, v_batch_id
      );
      v_inserted := v_inserted + 1;
    end if;

    select id into v_pending_id from public.users
    where student_id = v_student_id and status = 'pending'
    limit 1;

    if v_pending_id is not null then
      update public.users
      set status = 'active',
          department_id = p_department_id,
          current_semester_id = p_semester_id,
          session_label = coalesce(nullif(v_session_label, ''), session_label)
      where id = v_pending_id;

      insert into public.course_enrollments (course_id, student_id)
      select c.id, v_pending_id
      from public.courses c
      where c.department_id = p_department_id
        and c.semester_id = p_semester_id
        and c.is_active
      on conflict (course_id, student_id) do nothing;
    end if;
  end loop;

  update public.csv_import_batches
  set inserted_count = v_inserted,
      updated_count = v_updated,
      skipped_count = v_skipped
  where id = v_batch_id;

  perform public.log_audit(
    'valid_ids_imported',
    jsonb_build_object(
      'batch_id', v_batch_id,
      'department_id', p_department_id,
      'semester_id', p_semester_id,
      'inserted', v_inserted,
      'updated', v_updated,
      'skipped', v_skipped
    )
  );

  return jsonb_build_object(
    'inserted', v_inserted,
    'updated', v_updated,
    'skipped', v_skipped,
    'errors', to_jsonb(v_errors)
  );
end;
$$;

create or replace function public.admin_preview_promotion(
  p_department_id uuid,
  p_from_semester_id uuid,
  p_to_semester_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_items jsonb;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  if p_from_semester_id = p_to_semester_id then
    raise exception 'From and to semesters must be different.';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'student_id', u.student_id,
    'full_name', u.full_name,
    'current_semester', s.name
  ) order by u.student_id), '[]'::jsonb)
  into v_items
  from public.users u
  join public.semesters s on s.id = u.current_semester_id
  where u.role = 'student'
    and u.status = 'active'
    and u.department_id = p_department_id
    and u.current_semester_id = p_from_semester_id;

  return jsonb_build_object(
    'count', jsonb_array_length(v_items),
    'items', v_items
  );
end;
$$;

create or replace function public.admin_promote_students(
  p_department_id uuid,
  p_from_semester_id uuid,
  p_to_semester_id uuid
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_batch_id uuid;
  v_count integer := 0;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  if p_from_semester_id = p_to_semester_id then
    raise exception 'From and to semesters must be different.';
  end if;
  if not exists (select 1 from public.semesters where id = p_to_semester_id) then
    raise exception 'Target semester not found.';
  end if;

  insert into public.promotion_batches (
    department_id, from_semester_id, to_semester_id, created_by
  )
  values (p_department_id, p_from_semester_id, p_to_semester_id, auth.uid())
  returning id into v_batch_id;

  with updated as (
    update public.users
    set current_semester_id = p_to_semester_id
    where role = 'student'
      and status = 'active'
      and department_id = p_department_id
      and current_semester_id = p_from_semester_id
    returning id
  )
  insert into public.promotion_items (
    batch_id, user_id, from_semester_id, to_semester_id
  )
  select v_batch_id, id, p_from_semester_id, p_to_semester_id
  from updated;

  get diagnostics v_count = row_count;

  update public.promotion_batches
  set promoted_count = v_count
  where id = v_batch_id;

  perform public.log_audit(
    'promotion',
    jsonb_build_object(
      'batch_id', v_batch_id,
      'department_id', p_department_id,
      'from_semester_id', p_from_semester_id,
      'to_semester_id', p_to_semester_id,
      'count', v_count
    )
  );

  return v_count;
end;
$$;

create or replace function public.admin_device_requests()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_requests jsonb;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', r.id,
    'user_id', r.user_id,
    'users', jsonb_build_object(
      'full_name', u.full_name,
      'student_id', u.student_id
    ),
    'fingerprint_hash', r.fingerprint_hash,
    'platform', r.platform,
    'model', r.model,
    'status', r.status,
    'requested_at', r.requested_at
  ) order by case when r.status = 'pending' then 0 else 1 end, r.requested_at desc), '[]'::jsonb)
  into v_requests
  from public.device_change_requests r
  join public.users u on u.id = r.user_id;

  return v_requests;
end;
$$;

create or replace function public.admin_approve_device(p_device_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_request public.device_change_requests%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  select * into v_request from public.device_change_requests where id = p_device_id;
  if not found then
    raise exception 'Device request not found.';
  end if;

  update public.device_change_requests
  set status = 'approved', reviewed_by = auth.uid(), reviewed_at = now()
  where id = v_request.id;

  update public.devices
  set status = 'approved', approved_by = auth.uid(), approved_at = now()
  where id = v_request.device_id;

  perform public.log_audit(
    'device_approved',
    jsonb_build_object('request_id', v_request.id, 'user_id', v_request.user_id)
  );
end;
$$;

create or replace function public.admin_revoke_device(p_device_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_request public.device_change_requests%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;
  select * into v_request from public.device_change_requests where id = p_device_id;
  if not found then
    raise exception 'Device request not found.';
  end if;

  update public.device_change_requests
  set status = 'revoked', reviewed_by = auth.uid(), reviewed_at = now()
  where id = v_request.id;

  update public.devices
  set status = 'revoked', approved_by = auth.uid(), approved_at = now()
  where id = v_request.device_id;

  perform public.log_audit(
    'device_revoked',
    jsonb_build_object('request_id', v_request.id, 'user_id', v_request.user_id)
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Row level security
-- ---------------------------------------------------------------------------
alter table public.departments enable row level security;
alter table public.semesters enable row level security;
alter table public.academic_terms enable row level security;
alter table public.settings enable row level security;
alter table public.users enable row level security;
alter table public.valid_student_ids enable row level security;
alter table public.csv_import_batches enable row level security;
alter table public.devices enable row level security;
alter table public.device_change_requests enable row level security;
alter table public.courses enable row level security;
alter table public.course_enrollments enable row level security;
alter table public.class_sessions enable row level security;
alter table public.attendance_records enable row level security;
alter table public.audit_logs enable row level security;
alter table public.promotion_batches enable row level security;
alter table public.promotion_items enable row level security;

drop policy if exists departments_read on public.departments;
create policy departments_read on public.departments for select using (true);

drop policy if exists semesters_read on public.semesters;
create policy semesters_read on public.semesters for select using (true);

drop policy if exists terms_read on public.academic_terms;
create policy terms_read on public.academic_terms for select using (true);

drop policy if exists settings_read on public.settings;
create policy settings_read on public.settings for select to authenticated using (true);

drop policy if exists users_read_self_or_admin on public.users;
create policy users_read_self_or_admin on public.users
for select using (id = auth.uid() or public.is_admin());

drop policy if exists courses_read on public.courses;
create policy courses_read on public.courses
for select using (
  public.is_admin()
  or teacher_id = auth.uid()
  or public.is_enrolled_in_course(id)
);

drop policy if exists enrollments_read on public.course_enrollments;
create policy enrollments_read on public.course_enrollments
for select using (
  student_id = auth.uid()
  or public.is_admin()
  or public.is_course_teacher(course_id)
);

drop policy if exists sessions_read on public.class_sessions;
create policy sessions_read on public.class_sessions
for select using (
  public.is_admin()
  or teacher_id = auth.uid()
  or public.is_enrolled_in_course(course_id)
);

drop policy if exists attendance_read on public.attendance_records;
create policy attendance_read on public.attendance_records
for select using (
  student_id = auth.uid()
  or public.is_admin()
  or public.is_session_teacher(session_id)
);

drop policy if exists audit_admin_read on public.audit_logs;
create policy audit_admin_read on public.audit_logs
for select using (public.is_admin());

drop policy if exists import_batches_admin_read on public.csv_import_batches;
create policy import_batches_admin_read on public.csv_import_batches
for select using (public.is_admin());

drop policy if exists promotion_batches_admin_read on public.promotion_batches;
create policy promotion_batches_admin_read on public.promotion_batches
for select using (public.is_admin());

drop policy if exists promotion_items_admin_read on public.promotion_items;
create policy promotion_items_admin_read on public.promotion_items
for select using (public.is_admin());

drop policy if exists devices_admin_read on public.devices;
create policy devices_admin_read on public.devices
for select using (public.is_admin());

drop policy if exists device_requests_admin_read on public.device_change_requests;
create policy device_requests_admin_read on public.device_change_requests
for select using (public.is_admin());

-- Direct writes are never allowed. All writes go through security-definer RPCs.
drop policy if exists no_direct_write on public.users;
create policy no_direct_write on public.users for all using (false) with check (false);
drop policy if exists no_direct_write on public.courses;
create policy no_direct_write on public.courses for all using (false) with check (false);
drop policy if exists no_direct_write on public.course_enrollments;
create policy no_direct_write on public.course_enrollments for all using (false) with check (false);
drop policy if exists no_direct_write on public.class_sessions;
create policy no_direct_write on public.class_sessions for all using (false) with check (false);
drop policy if exists no_direct_write on public.attendance_records;
create policy no_direct_write on public.attendance_records for all using (false) with check (false);

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------
grant usage on schema public to anon, authenticated;

grant select on public.departments, public.semesters, public.academic_terms
  to anon, authenticated;

grant select on public.users, public.courses, public.course_enrollments,
  public.class_sessions, public.attendance_records, public.settings,
  public.audit_logs, public.csv_import_batches, public.promotion_batches,
  public.promotion_items
  to authenticated;

-- Device secrets and activation lists must never be readable directly.
revoke all on public.devices from anon, authenticated;
revoke all on public.device_change_requests from anon, authenticated;
revoke all on public.valid_student_ids from anon, authenticated;

grant execute on function public.get_my_profile() to authenticated;
grant execute on function public.register_student(text, text, uuid, uuid, text, text) to authenticated;
grant execute on function public.register_teacher(text, text, uuid) to authenticated;
grant execute on function public.bind_device(text, text, text, text, text) to authenticated;
grant execute on function public.create_course(text, text, uuid, uuid, uuid, text, text, text) to authenticated;
grant execute on function public.start_session(uuid) to authenticated;
grant execute on function public.fetch_token_batch(uuid, integer) to authenticated;
grant execute on function public.get_live_roster(uuid) to authenticated;
grant execute on function public.manual_attendance(uuid, uuid, text, text) to authenticated;
grant execute on function public.roll_call(uuid, text, jsonb) to authenticated;
grant execute on function public.close_session(uuid) to authenticated;
grant execute on function public.get_attendance_sheet(uuid) to authenticated;
grant execute on function public.get_open_session(uuid) to authenticated;
grant execute on function public.mark_present_ble(uuid, text, integer, text, text) to authenticated;
grant execute on function public.get_student_course_summary(uuid) to authenticated;
grant execute on function public.admin_approve_user(uuid) to authenticated;
grant execute on function public.admin_reject_user(uuid) to authenticated;
grant execute on function public.admin_import_valid_ids(uuid, uuid, jsonb) to authenticated;
grant execute on function public.admin_preview_promotion(uuid, uuid, uuid) to authenticated;
grant execute on function public.admin_promote_students(uuid, uuid, uuid) to authenticated;
grant execute on function public.admin_device_requests() to authenticated;
grant execute on function public.admin_approve_device(uuid) to authenticated;
grant execute on function public.admin_revoke_device(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Seed reference data
-- ---------------------------------------------------------------------------
insert into public.departments (name, code) values
  ('Computer Science & Engineering', 'CSE'),
  ('Electrical & Electronic Engineering', 'EEE'),
  ('Business Administration', 'BBA')
on conflict (code) do nothing;

insert into public.semesters (number, name)
select i, 'Semester ' || i
from generate_series(1, 12) as i
on conflict (number) do nothing;

insert into public.academic_terms (name, starts_on, ends_on, is_active) values
  ('Spring 2026', '2026-01-01', '2026-05-31', true),
  ('Summer 2026', '2026-06-01', '2026-09-30', false),
  ('Fall 2026', '2026-10-01', '2027-02-28', true)
on conflict (name) do nothing;

insert into public.settings (
  id, attendance_threshold, late_after_minutes, token_ttl_seconds,
  offline_grace_seconds, rssi_threshold
)
values (1, 75, 10, 30, 300, -70)
on conflict (id) do nothing;
