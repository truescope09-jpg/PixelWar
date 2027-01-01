-- Safe to re-run before the event. It ERASES participants and the timer (admins are kept).
drop table if exists codes,challenge_sessions,challenge_assignments,participants,settings cascade;
drop function if exists my_state(),enter(text),assign_challenge(text),enter_with_code(text,text),start_challenge(),submit_work(text,text),admin_codes(int),admin_data(),admin_reset(uuid),admin_open(boolean),admin_pause(uuid),admin_pause(),check_admin(),enter(text,text),one(uuid),event_clock(),submit_work(text,text,text,text),admin_start(),admin_stop();
create table participants(id uuid primary key default gen_random_uuid(),participant_name text not null check(length(participant_name) between 2 and 40),created_at timestamptz default now());
create unique index on participants(lower(participant_name));
create table challenge_assignments(id uuid primary key default gen_random_uuid(),participant_id uuid unique not null references participants on delete cascade,season text,brand text,product text,assigned_at timestamptz default now(),unique(season,brand,product));
create table challenge_sessions(id uuid primary key default gen_random_uuid(),participant_id uuid unique not null references participants on delete cascade,website text,poster text,submitted_at timestamptz);
create table settings(id int primary key default 1,entry_code text default '0460',registration_open boolean default true,start_time timestamptz,end_time timestamptz,paused_left int);
insert into settings default values;
create table if not exists admins(user_id uuid primary key);
alter table participants enable row level security;
alter table challenge_assignments enable row level security;
alter table challenge_sessions enable row level security;
alter table settings enable row level security;
alter table admins enable row level security;

create function one(pid uuid) returns json language sql security definer set search_path=public as $$
 select json_build_object('name',p.participant_name,'season',a.season,'brand',a.brand,'product',a.product,'website',s.website,'poster',s.poster)
 from participants p join challenge_assignments a on a.participant_id=p.id join challenge_sessions s on s.participant_id=p.id where p.id=pid $$;
revoke execute on function one(uuid) from public,anon,authenticated;

create function enter(p_name text,p_code text) returns json language plpgsql security definer set search_path=public as $$
declare pid uuid; n int;
 s text[]:=string_to_array('SUMMER,WINTER,SPRING,AUTUMN',',');
 b text[]:=string_to_array('Nike,Adidas,Puma,Samsung,Apple,Sony,JBL,boAt,Lenovo,Dell,HP,Coca-Cola,Starbucks,Zara,IKEA,NOVARA,VELORA,FROSTLY,BLOOMORA,ZENVIA,URBANIX,AURORA LIVING,TROPICOVE,NEXORA,LUMORA,EVERMINT,SOLVANA,PIXORA,VENTIQ,AEROVYN',',');
 p text[]:=string_to_array('Smart Water Bottle,Wireless Headphones,Running Shoes,Skincare Serum,Smart Watch,Travel Backpack,Coffee Maker,Sunglasses,Portable Bluetooth Speaker,Organic Green Tea,Smart Desk Lamp,Fitness Tracker,Perfume,Electric Scooter,Reusable Water Bottle,Gaming Keyboard,Winter Jacket,Sports Sneakers,Hair Care Kit,Smart Home Device,Digital Camera,Gaming Mouse,Protein Snack Bar,Eco-Friendly Furniture,Luxury Handbag,Smart Ring,Wireless Charging Pad,Camping Tent,Facial Moisturizer,Solar Power Bank',',');
begin
 if p_code is distinct from (select entry_code from settings) then raise exception 'Wrong entry code'; end if;
 select id into pid from participants where lower(participant_name)=lower(trim(p_name));
 if found then return one(pid)::jsonb || '{"existing":true}'; end if;
 if not (select registration_open from settings) then raise exception 'Registration is closed'; end if;
 insert into participants(participant_name) values(trim(p_name)) returning id into pid;
 for i in 1..50 loop
  insert into challenge_assignments(participant_id,season,brand,product)
  values(pid,s[1+floor(random()*4)::int],b[1+floor(random()*30)::int],p[1+floor(random()*30)::int]) on conflict do nothing;
  get diagnostics n=row_count; exit when n=1;
 end loop;
 if n=0 then raise exception 'Could not assign, try again'; end if;
 insert into challenge_sessions(participant_id) values(pid);
 return one(pid);
end $$;

create function event_clock() returns json language sql security definer set search_path=public as $$
 select json_build_object('end_time',end_time,'paused_left',paused_left,'now',now()) from settings $$;

create function submit_work(p_name text,p_code text,p_website text,p_poster text) returns void language plpgsql security definer set search_path=public as $$
begin
 if p_code is distinct from (select entry_code from settings) then raise exception 'Wrong entry code'; end if;
 if p_poster is null or p_poster !~ '^https://\S+$' then raise exception 'Poster image link is required'; end if;
 if p_website is not null and p_website !~ '^https://\S+$' then raise exception 'Website link must start with https://'; end if;
 if not exists(select 1 from settings where paused_left is not null or now()<=end_time) then raise exception 'Submissions are closed'; end if;
 update challenge_sessions set website=p_website,poster=p_poster,submitted_at=now()
 where participant_id=(select id from participants where lower(participant_name)=lower(trim(p_name)));
end $$;

create function check_admin() returns void language plpgsql security definer set search_path=public as $$
begin if not exists(select 1 from admins where user_id=auth.uid()) then raise exception 'Not an administrator'; end if; end $$;

create function admin_start() returns void language plpgsql security definer set search_path=public as $$
begin perform check_admin(); update settings set start_time=now(),end_time=now()+interval '90 minutes' where id=1 and start_time is null; end $$;

create function admin_pause() returns void language plpgsql security definer set search_path=public as $$
begin perform check_admin();
 update settings set
  paused_left=case when paused_left is null then greatest(0,extract(epoch from end_time-now())::int) end,
  end_time=case when paused_left is not null then now()+make_interval(secs=>paused_left) end
 where id=1 and start_time is not null;
end $$;

create function admin_stop() returns void language plpgsql security definer set search_path=public as $$
begin perform check_admin(); update settings set start_time=null,end_time=null,paused_left=null where id=1; end $$;

create function admin_data() returns json language plpgsql security definer set search_path=public as $$
begin perform check_admin();
 return json_build_object('open',(select registration_open from settings),
 'rows',coalesce((select json_agg(x order by x.assigned_at) from(
  select p.id,p.participant_name name,a.season,a.brand,a.product,a.assigned_at,s.website,s.poster,s.submitted_at,
  case when s.submitted_at is null then 'not submitted' else 'submitted' end status
  from participants p join challenge_assignments a on a.participant_id=p.id join challenge_sessions s on s.participant_id=p.id)x),'[]'));
end $$;

create function admin_reset(p_id uuid) returns void language plpgsql security definer set search_path=public as $$
begin perform check_admin(); delete from participants where id=p_id; end $$;

create function admin_open(p_open boolean) returns void language plpgsql security definer set search_path=public as $$
begin perform check_admin(); update settings set registration_open=p_open where id=1; end $$;

insert into storage.buckets(id,name,public,allowed_mime_types,file_size_limit)
values('posters','posters',true,array['image/jpeg','image/png']::text[],10485760)
on conflict(id) do update set public=true,allowed_mime_types=excluded.allowed_mime_types,file_size_limit=excluded.file_size_limit;

drop policy if exists "Anon can upload posters" on storage.objects;
drop policy if exists "Public can upload posters" on storage.objects;
create policy "Public can upload posters"
on storage.objects for insert to public
with check(bucket_id='posters');

