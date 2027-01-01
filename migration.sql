-- Apply this to the existing live Supabase project without deleting participant data.

create or replace function submit_work(p_name text,p_code text,p_website text,p_poster text) returns void language plpgsql security definer set search_path=public as $$
begin
 if p_code is distinct from (select entry_code from settings) then raise exception 'Wrong entry code'; end if;
 if p_poster is null or p_poster !~ '^https://\S+$' then raise exception 'Poster image link is required'; end if;
 if p_website is not null and p_website !~ '^https://\S+$' then raise exception 'Website link must start with https://'; end if;
 if not exists(select 1 from settings where paused_left is not null or now()<=end_time) then raise exception 'Submissions are closed'; end if;
 update challenge_sessions set website=p_website,poster=p_poster,submitted_at=now()
 where participant_id=(select id from participants where lower(participant_name)=lower(trim(p_name)));
end $$;

create or replace function admin_data() returns json language plpgsql security definer set search_path=public as $$
begin perform check_admin();
 return json_build_object('open',(select registration_open from settings),
 'rows',coalesce((select json_agg(x order by x.assigned_at) from(
  select p.id,p.participant_name name,a.season,a.brand,a.product,a.assigned_at,s.website,s.poster,s.submitted_at,
  case when s.submitted_at is null then 'not submitted' else 'submitted' end status
  from participants p join challenge_assignments a on a.participant_id=p.id join challenge_sessions s on s.participant_id=p.id)x),'[]'));
end $$;

insert into storage.buckets(id,name,public,allowed_mime_types,file_size_limit)
values('posters','posters',true,array['image/jpeg','image/png']::text[],10485760)
on conflict(id) do update set public=true,allowed_mime_types=excluded.allowed_mime_types,file_size_limit=excluded.file_size_limit;

drop policy if exists "Anon can upload posters" on storage.objects;
drop policy if exists "Public can upload posters" on storage.objects;
create policy "Public can upload posters"
on storage.objects for insert to public
with check(bucket_id='posters');
