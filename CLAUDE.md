# Food Cost Calculator — project brief for Claude

Food-cost / pour-cost calculator for two separately run restaurants: **Sambal** and **Sabang Merauke**
(TekTek was removed). Each restaurant has its own logins, suppliers, ingredients, prices and recipes, and a
login can only see the restaurant(s) it belongs to. Target URL: **https://cost.sambal.to** (subdomain; the main
sambal.to site is on a website builder and stays as is).

## Files

| File | What it is |
|---|---|
| `index.html` | The whole app: one static page, vanilla JS, no build step. Supabase keys go in `window.FOODCOST_CONFIG` near the top. With empty keys it runs in **demo mode** (sample data in localStorage). |
| `schema.sql` | Supabase/Postgres schema, row-level security, triggers, seeds the two restaurants. Run once on a new project. |
| `SETUP.md` | Non-technical go-live guide for the owner (Supabase → Netlify → DNS → staff). |

An embedded `<script type="application/json" id="starter">` in `index.html` holds Sambal's data converted from
`Sambal COGS Table.xlsx` (Sambal only; Sabang Merauke starts empty).

## Stack & hosting

- **Supabase**: Postgres + email/password auth (`@supabase/supabase-js@2.45.4` UMD from jsDelivr, loaded only when keys are set). Public sign-ups disabled; staff are invited.
- **Netlify** (drag-and-drop deploy of a folder containing only `index.html`), custom domain `cost.sambal.to` via a CNAME `cost → <site>.netlify.app` at the website builder's DNS.
- Supabase Auth → URL Configuration: Site URL and Redirect URL = `https://cost.sambal.to` (needed for invite and password-reset links).

## Access model

- `members(email, restaurant_id)` decides access. `is_member(rid)` (security definer) is used by RLS on every table.
- The owner is added to both restaurants → gets a restaurant switcher in the sidebar. Staff get one row.
- A signed-in user with no `members` row sees "No restaurant yet".
- `restaurants`: members can select and update (targets only); no insert/delete from the app. The app updates restaurants with `.update()`, not upsert (upsert would hit the missing INSERT policy).
- Every change is stamped with `updated_at` / `updated_by` (email from the JWT) by the `stamp_row` trigger.

## Data model (all tables except `restaurants` carry `restaurant_id`)

- `suppliers` — name, contact, phone, email, notes.
- `ingredients` — `dept` (`kitchen` | `bar` | `both`), `base_type` (`w` grams / `v` ml / `c` each), `yield_pct`, optional conversion `alt_qty`+`alt_unit` (e.g. 1 each = 50 g), `preferred_supplier_id`.
- `purchases` — price history: `price` for `qty × size unit` (e.g. $50 for 150 × 1 each; $48 for 12 × 500 ml). Never overwritten; each delivery is a new row.
- `recipes` — `dept` (`kitchen` | `bar`), `is_sub` (sub-recipe / bar base), `yield_qty` + `yield_unit` (portions for dishes; g/ml/each for subs), `selling_price`, optional per-recipe `target_pct`.
- `recipe_lines` — one of: `ingredient_id`, `sub_recipe_id`, or neither = **fixed-cost line** (`label`, `note`, `manual_cost` per portion).
- Composite foreign keys `(x_id, restaurant_id)` stop cross-restaurant links at the database level. Needs Postgres 15+ (`on delete set null (col)`).

## Costing rules (implemented in `index.html`, "cost engine" section)

- Ingredient price = latest purchase from the **preferred supplier**; if none, latest from any supplier (flagged).
- Cost per base unit = price ÷ (qty × size, converted to g / ml / each). Usable cost = that ÷ yield %.
- Units: g, kg, `oz wt`, lb · ml, l, **`oz` = 30 ml (bar convention, matches the COGS sheet)**, tsp, tbsp, cup, fl oz, gal · each, dozen · portion.
- Sub-recipe cost per yield unit = batch cost ÷ yield; used as an ingredient in other recipes. Cycles are blocked.
- Missing prices / empty fixed costs count as **$0 with a warning** ("Missing N prices"), like the original sheet. Unconvertible units or deleted references make the cost incomplete.
- Food/pour cost % = cost per portion ÷ selling price. Suggested price = cost ÷ target, rounded **up** to $0.25.
- Targets per restaurant: `target_pct` (kitchen, default 30) and `bar_target_pct` (bar, default 22); a recipe can override.
- Overview alerts: items over target, ingredients whose latest price rose > 2% in the last 60 days (vs the previous purchase from the same supplier) with affected recipes, and incomplete items.

## App structure

- Hash routes: `#overview`, `#kitchen`, `#bar`, `#ingredients`, `#suppliers`, `#recipe-<uuid>`, `#ingredient-<uuid>`.
- All data for the user's restaurants is loaded into memory (`S`), filtered by the current restaurant (`RID`) with `mine(table)`. Writes go through `put()` / `del()` → backend (`Live` = Supabase, `Demo` = localStorage). Fields autosave on `change` via `data-t / data-id / data-f` attributes.
- Every value from data is escaped with `esc()` before going into HTML.
- Design: Sambal green `#1a3020` + cream `#fffcf6`, Plus Jakarta Sans, light/dark via `light-dark()` tokens; sidebar on desktop, bottom tabs under 760px.
- "Load Sambal's COGS sheet" button appears on the Overview of an **empty** restaurant named Sambal; it bulk-inserts the starter data with fresh UUIDs.

## Imported COGS data (Sambal)

- Bar: 21 bases + 16 drinks, fully linked to the bar price list; costs match the sheet.
- Kitchen: 29 dishes as fixed-cost lines (the sheet has costs per line, not quantities) — staff can replace lines with real ingredients.
- 140 ingredients, 87 price entries; 72 ingredients have no price yet. Where the sheet listed two suppliers, the cheaper one is preferred.
- Known sheet issues: Rendang total ($20.47) doesn't match its lines ($7.64); Rice & Shine egg white priced as a whole carton in the sheet; kitchen salt price ($141.43 / 1.36 kg) skipped.

## Status

- Demo works and was tested (desktop + phone widths). Live mode (Supabase auth, RLS, import) has **not** been run against a real project yet.
- Next: owner creates the Supabase project, runs `schema.sql`, pastes Project URL + anon key into `index.html`, deploys to Netlify, adds the CNAME, adds `members` rows + invites, then clicks "Load Sambal's COGS sheet".
- After go-live, verify: a Sambal-only login cannot read Sabang Merauke rows (try a direct `select` with that user's session), invite + password reset links land on cost.sambal.to.

## Rules when changing this project

- Never put the Supabase `service_role` key or DB password in `index.html` or any file; only the anon key belongs in the page.
- Keep it a single static `index.html` with no build step (the owner deploys by drag and drop).
- Schema changes: write them as a new migration SQL snippet for the owner to run, not by editing `schema.sql` alone (the live DB won't re-run it).
- Keep restaurants isolated: any new table gets `restaurant_id`, RLS with `is_member(restaurant_id)`, and composite FKs.
