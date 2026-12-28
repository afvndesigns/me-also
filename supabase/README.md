# Supabase Setup Guide (5 Minutes · ₹0 Free Tier)

Connect your **Admin & Superadmin** portal to Supabase for real authentication, PostgreSQL database storage, cloud poster frame hosting, role-based access control (RLS), audit logs, and live analytics — while keeping **visitor personal photos 100% private in their browser**.

## Step 1 — Create Free Supabase Project
1. Go to [supabase.com](https://supabase.com/) and create a free account.
2. Click **New Project** (choose a region close to India, e.g. `ap-south-1` Mumbai).
3. Wait ~1 minute for the project to finish provisioning.

## Step 2 — Run the Database Schema
1. Open **SQL Editor → New Query** in your Supabase dashboard.
2. Copy the entire contents of [`schema.sql`](./schema.sql) and paste it in.
3. Click **Run**. This creates:
   - Tables: `profiles`, `events`, `event_stats`, `audit_logs`
   - Public CDN Storage bucket: `frames` (10 MB max, PNG/WebP/JPG only)
   - Strict **Row Level Security (RLS)** policies + role-escalation protection trigger
   - Secure RPC functions: `increment_event_stat` and `superadmin_set_role`

## Step 3 — Connect Your Website (`config.js`)
1. In Supabase, go to **Project Settings → API** (or **API Keys**).
2. Copy your **Project URL** (e.g. `https://xyzcompany.supabase.co`) and **anon / publishable key** *(NEVER copy the `service_role` / secret key!)*.
3. Open [`../config.js`](../config.js) and paste both values:
   ```js
   window.APP_SUPABASE_CONFIG = {
     url: 'https://YOUR-PROJECT.supabase.co',
     anonKey: 'YOUR_PUBLIC_ANON_OR_PUBLISHABLE_KEY'
   };
   ```
4. Commit & push `config.js` to GitHub (`afvndesigns/me-also`).

## Step 4 — Configure Auth Redirect URLs
In Supabase → **Authentication → URL Configuration**:
- **Site URL:** `https://afvndesigns.github.io/me-also/`
- **Redirect URLs:** add `https://afvndesigns.github.io/me-also/admin/`

## Step 5 — Promote Your First Superadmin Account
1. Open **https://afvndesigns.github.io/me-also/admin/** and create your account using **Sign Up**.
2. Confirm your email (if email confirmation is enabled in Supabase).
3. In Supabase **SQL Editor**, run:
   ```sql
   update public.profiles
   set role = 'superadmin'
   where email = 'YOUR_EMAIL_HERE';
   ```
4. Refresh **`/admin/`** — you'll see the **SUPERADMIN** badge and the **Superadmin Panel** button!

## Role Permissions Summary

| Feature | Visitor (`anon`) | User | Admin | Superadmin |
|---|:---:|:---:|:---:|:---:|
| Use published poster links | ✓ | ✓ | ✓ | ✓ |
| Create/edit **own** events & frames | — | — | ✓ | ✓ |
| Edit/delete **any** admin's events | — | — | — | ✓ |
| View stats for **own** events | — | — | ✓ | ✓ |
| View **all** events & global stats | — | — | — | ✓ |
| Promote / demote Admins | — | — | — | ✓ |
| View immutable **Audit Logs** | — | — | — | ✓ |

> **Security Tip:** Visitor photos are **never** uploaded to Supabase. Only the poster frame template (`frames` bucket), event configuration, and anonymous counts (`generated`, `downloaded`, `shared`) are stored.
