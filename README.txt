SETUP (needed when students use their own computers)
1. Create a project at supabase.com.
2. SQL Editor: paste all of setup.sql and run it.
3. Authentication > Users: add your admin email and password, copy the user ID, then run:
   insert into admins values ('PASTE-USER-ID') on conflict do nothing;
4. In index.html fill SUPABASE_URL and SUPABASE_ANON_KEY (anon/publishable key only).
5. Upload index.html to Netlify, Vercel or GitHub Pages. Admin page: your-link/#admin

EVENT DAY
- Entry code is 0460. Each student should type name + roll number so no two are the same.
- When everyone has entered, press START TIMER on the main page (log in as admin first).
- Change the code: update settings set entry_code='NEW';

WITHOUT SUPABASE (demo mode) everything is saved in one browser only.
