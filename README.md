# EventHub

EventHub is a responsive event-management demo built with React, TypeScript, Vite, Tailwind CSS, Recharts, Framer Motion, Lucide, and QRCode React.

## Run on Windows

1. Install [Node.js LTS](https://nodejs.org/) and open this folder in VS Code.
2. In VS Code, select **Terminal → New Terminal**.
3. Run:

   ```powershell
   npm install
   npm run dev
   ```

4. Open the local URL Vite prints (usually `http://localhost:5173`).

To make a production build, run `npm run build`; to preview that build, run `npm run preview`.

## Demo walkthrough

The app opens in the organizer view. The **Organizer / Participant** switch at the lower right changes panels.

1. In organizer view, review the overview cards and registration chart.
2. Create and publish an event from **Create event**. It appears immediately in **Events** and the participant discovery view.
3. Switch to participant view, open the new event, and register. A QR event pass is generated.
4. Return to organizer view and open **QR check-in**. Enter the pass ID to record attendance; a second check-in is rejected.
5. Use **Participants → Export CSV** to download the attendee list, and **Announcements** to publish an update.
6. Open **Analytics** to view the current event and attendance data.

The seeded events and attendees are local demo data, and changes persist in this browser's local storage. Use the **Light mode** control in the sidebar to switch themes. The event pass download uses the browser's print dialog, where it can be saved as PDF.

## Supabase setup and production work

`supabase/schema.sql` defines the intended PostgreSQL tables, row-level policies, event-capacity registration function, and one-time check-in function. In a Supabase project, run the SQL from **SQL Editor**. Create organizer accounts through a trusted admin workflow; the schema intentionally prevents users from granting themselves organizer access.

Copy `.env.example` to `.env.local` and fill in the project's URL and anon key. The current UI is a local-first hackathon demo: it does **not** yet use Supabase Auth, Storage, or the database at runtime. The SQL schema is a backend foundation, not a claim that remote persistence or authentication is connected. Do not put a Supabase service-role key in browser code. Before using this with real attendees, wire the UI to Supabase Auth and the schema RPCs, configure organizer provisioning and storage policies, and validate the policies in a Supabase project.

## Deploy to Vercel

1. Push this folder to a GitHub repository.
2. Import the repository in Vercel. The Vite defaults are `npm run build` and `dist`.
3. Add environment variables from `.env.example` in Vercel if/when the app's Supabase client integration is added.
4. Deploy. Keep secrets out of source control.

## GitHub (optional)

```powershell
git init
git add .
git commit -m "Build EventHub demo"
git branch -M main
git remote add origin https://github.com/YOUR-USER/YOUR-REPOSITORY.git
git push -u origin main
```

## 2–3 minute presentation

“Event information, signups, updates, and entry checks often live in separate places. EventHub puts the attendee and organizer journey in one responsive workspace. Organizers can publish an event in seconds, track registrations and capacity, message attendees, export their list, and verify each QR pass at the door. Participants can discover events by category, register, and keep a scannable pass with their plans. The overview and analytics make activity visible at a glance. We’ve designed the data model with role-based access and database capacity checks in mind, and this demo runs immediately in a browser with local persistence. The next step for a live deployment is connecting the prepared Supabase schema to authentication and storage.”
