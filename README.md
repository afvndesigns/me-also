# Darul Falah Convocation — Photo Frame Generator & Admin Studio

A free (**₹0**), fast, privacy-first poster generator with a full **Admin Poster Studio** for creating and sharing poster links for any event — no backend, database, API, or watermark.

## What's Inside

| File / Folder | Purpose |
|---|---|
| `index.html` | Visitor-facing poster generator (mobile & desktop responsive) |
| `admin/index.html` | **Admin Poster Studio** — upload frames, cut white boxes, position name/slot, save campaigns & generate links |
| `admin.html` | Redirect helper so both `/admin` and `/admin.html` work |
| `db.js` | Shared browser `IndexedDB` store connecting Admin previews → Visitor page |
| `campaigns/darul-falah-2026.json` | Published campaign config for the default convocation poster |
| `frame.webp` / `frame.png` | Clean transparent master frames (`1440 × 2560` HD, sample name removed) |
| `IMG-20261227-WA0066.jpg` | Original untouched poster image |

---

## How Visitors Use It (3 Simple Steps)

1. **Upload Photo (`ഫോട്ടോ ചേർക്കുക`)** — Tap **Your Photo Here** on the poster or **Upload Your Photo**. Drag or pinch-to-zoom to frame your face.
2. **Enter Name (`പേര് എഴുതുക`)** — Type your name in Malayalam or English (press Enter for 2 lines). Long names automatically resize to fit neatly.
3. **Download HD (`ഡൗൺലോഡ് ചെയ്യുക`)** — Tap **Download HD Poster** to save a crisp `1440 × 2560` PNG (or long-press the ready preview on WhatsApp/Instagram).

---

## How Admin Uses the Admin Page (`/admin/`)

1. Open **`/admin/`** (or tap **Admin Studio** in the top bar).
2. Click **+ New** (or edit an existing campaign).
3. **Tab 1 — Frame**:
   - Upload any poster **PNG (transparent hole)** *or* **JPG (solid white photo box)**.
   - Transparent cutouts are detected automatically.
   - For JPGs with a white photo box, tap **Cut White Box** to convert it into transparency automatically.
   - Drag the yellow box directly on the preview (or drag its bottom-right corner to resize), or fine-tune with sliders.
4. **Tab 2 — Name**:
   - Type a sample Malayalam/English name & optional subtitle.
   - Pick the default font, color, alignment, size, or drag the name box directly on the poster.
5. **Tab 3 — Info**:
   - Set **Event Title**, **Campaign Slug** (e.g. `eid-2026`), **Date Badge**, **Tagline**, and **WhatsApp Share Caption**.
   - Optionally enter your live site URL (e.g. `https://afvndesigns.github.io/me-also/`) to auto-build public share links.
6. **Tab 4 — Link**:
   - Click **Save Campaign** → gives an instant preview link (`index.html?campaign=<id>`) on this browser.
   - **To share a public link with EVERYONE on WhatsApp/Instagram**:
     - **Easiest (1 file):** Click **Download Standalone `index.html`** and drop it into Cloudflare Pages.
     - **Multi-campaign mode:** Click **Download `.json`** + **Download `frame.png`**, upload both files into the `campaigns/` folder on your hosted site, and share:
       `https://<your-site>/?c=<slug>`

---

## Free Publishing (Choose Either — Both ₹0)

### Option A: Cloudflare Pages (Drag & Drop — 30 seconds)
1. Go to [dash.cloudflare.com](https://dash.cloudflare.com/) → **Workers & Pages** → **Create application** → **Drag and drop your files**.
2. Upload this folder (`index.html`, `admin/`, `admin.html`, `db.js`, `campaigns/`, `frame.webp`, `frame.png` — leave out `IMG-20261227-WA0066.jpg`).
3. Click **Save and Deploy** to receive your live `https://<project>.pages.dev` and `https://<project>.pages.dev/admin/` URLs.

### Option B: GitHub Pages (matches your `afvndesigns` setup)
1. Create a public repo on GitHub (e.g. `me-also`).
2. Push the files inside `/storage/emulated/0/public/me-also` (except `IMG-20261227-WA0066.jpg`).
3. In GitHub **Settings → Pages → Build and deployment**, select **Deploy from a branch → `main` / `/ (root)`**.
4. Your live links will be:
   - Visitor site: `https://afvndesigns.github.io/me-also/`
   - Admin Studio: `https://afvndesigns.github.io/me-also/admin/`
   - Example campaign link: `https://afvndesigns.github.io/me-also/?c=darul-falah-2026`

> **Privacy Note:** All visitor photos are processed 100% locally in the browser and are never uploaded anywhere. The optional Admin PIN is a casual local browser lock only (not server-side authentication).
