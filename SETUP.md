# Food Cost Calculator — setup guide

Goal: the calculator lives at **https://cost.sambal.to**, every staff member has their own login,
**Sambal and Sabang Merauke are completely separate** (own ingredients, suppliers, prices and recipes),
staff only see their own restaurant, and nobody else on the internet can see anything.

Why `cost.sambal.to` and not `sambal.to/cost`: website builders (Squarespace, Wix, Shopify) can't
host a custom app under a path of your main site. A subdomain is the standard way to do it and
your main website is not affected.

What you need (all free tiers are enough for 3 restaurants):
- **Supabase** – the database and staff logins (supabase.com)
- **Netlify** – hosts the page (netlify.com)
- Access to your domain's **DNS settings** in your website builder

Time: about 30 minutes.

---

## 1. Create the database (Supabase)

1. Sign up at supabase.com → **New project**. Name it `food-cost`, choose a region near you, save the database password somewhere safe.
2. When it's ready: left menu → **SQL Editor** → **New query**. Open `schema.sql`, copy everything, paste, click **Run**.
   You should see "Success". This creates the tables and your two restaurants (Sambal, Sabang Merauke), and locks
   every row so only staff linked to that restaurant can see it.
3. Left menu → **Authentication** → **Sign In / Providers** → **Email**:
   turn **off** "Allow new users to sign up". (Only people you invite can get in.)
4. **Authentication** → **URL Configuration**: set **Site URL** to `https://cost.sambal.to` and add the same address under **Redirect URLs**.
5. **Project Settings** → **API** (or **Data API**): copy the **Project URL** and the **anon public** key.

## 2. Connect the page to the database

Open `index.html` in a text editor (TextEdit in plain-text mode is fine). Near the top, fill in the two values:

```js
window.FOODCOST_CONFIG = {
  supabaseUrl: "https://YOUR-PROJECT.supabase.co",
  supabaseAnonKey: "eyJhbGciOi...your anon key..."
};
```

The anon key is meant to be public; the data is still protected because every table only allows signed-in staff.

## 3. Put it online (Netlify)

1. Make a new folder containing only `index.html`.
2. Go to app.netlify.com/drop and drag that folder onto the page. Sign up when asked so the site is kept.
3. **Domain management** → **Add a domain** → type `cost.sambal.to`. Netlify shows a value like `your-site-name.netlify.app`.

## 4. Point cost.sambal.to at it (in your website builder)

Add one **CNAME** record:

| Type  | Host / Name | Value / Points to             |
|-------|-------------|-------------------------------|
| CNAME | `cost`      | `your-site-name.netlify.app`  |

Where to find DNS settings:
- **Squarespace**: Settings → Domains → sambal.to → DNS
- **Wix**: Domains → ⋯ next to sambal.to → Manage DNS records
- **Shopify**: Settings → Domains → sambal.to → Domain settings → Edit DNS settings

It can take from a few minutes up to a few hours. Netlify turns on HTTPS automatically after that.

## 5. Add staff (two steps per person)

**a) Link their email to a restaurant.** Supabase → **SQL Editor** → run one line per person:

```sql
-- you (the owner) — sees both restaurants, with a switcher in the sidebar
insert into members (email, restaurant_id) select 'you@yourmail.com', id from restaurants;

-- Sambal staff
insert into members (email, restaurant_id) select 'cook@yourmail.com', id from restaurants where name = 'Sambal';

-- Sabang Merauke staff
insert into members (email, restaurant_id) select 'chef@yourmail.com', id from restaurants where name = 'Sabang Merauke';
```

(Or use **Table Editor** → `members` → **Insert row**: type the email and pick the restaurant.)

**b) Invite them.** **Authentication** → **Users** → **Add user** → **Send invitation**, same email.
They click the link in the email, choose a password, and land in their restaurant. From then on they sign
in at https://cost.sambal.to. "Forgot password?" on the sign-in screen sends a reset link.

Someone signed in without a `members` row sees "No restaurant yet" and no data.

To remove someone: delete their `members` row(s) and **Authentication** → **Users** → ⋯ → **Delete user**.

Every change is stamped with the email of whoever made it, so you can see who changed a price or recipe.

## 6. Load Sambal's existing COGS sheet

Sign in as someone linked to Sambal. Sambal's overview shows **Load Sambal's COGS sheet** — click it once.
It adds everything from `Sambal COGS Table.xlsx`:
- **Bar**: 21 bases (syrups, juices, premixes) and 16 cocktails/mocktails, fully linked to the bar price list, so costs update when prices change.
- **Kitchen**: 29 dishes. The sheet stores a cost per line (e.g. "Garnish $0.01") rather than quantities, so these come in as
  *fixed-cost lines* with the sheet's notes. Replace any line with a real ingredient whenever you like.
- **Ingredients**: 140 (kitchen + bar), with every price the sheet had. 72 have no price in the sheet yet — use the
  **Only without a price** filter on the Ingredients page to work through them.

Sabang Merauke starts empty.

## 7. Updating the app later

Edit `index.html` (keep your two keys) and drag the folder onto Netlify again (**Deploys** → drag and drop). Data is not affected.

---

## How the costing works

- **Kitchen and Bar** are separate tabs with separate targets (default 30% food cost, 22% pour cost — change on the Overview).
  Bar recipes use **oz = 30 ml**. Ingredients are tagged Kitchen, Bar or both.
- **Price used in recipes** = latest price from the ingredient's **preferred supplier**. If that supplier has no price yet, the latest price from any supplier is used and flagged.
- **Cost per unit** = price paid ÷ (quantity × size). Example: $50 ÷ 150 eggs = $0.333 per egg. A case of ketchup: $39 ÷ (12 × 1 L) = $3.25/L.
- **Yield %**: usable cost = cost ÷ yield. Shallots at $3.97/kg with 85% yield cost $4.67 per usable kg.
- **Conversions**: an ingredient bought by count can be used by weight or volume once you set e.g. "1 each = 50 g" (eggs) or "1 each = 25 ml" (lime juice).
- **Sub-recipes** (house sambal, peanut sauce, stock): cost per kg / litre / portion is worked out from their own lines, then used in dishes.
- **Food cost %** = portion cost ÷ selling price. **Suggested price** = portion cost ÷ target %, rounded up to the next $0.25. Selling prices are before tax.
- **Alerts** (Overview): dishes over target, ingredients whose price rose more than 2% in the last 60 days and which dishes they hit, and dishes with missing prices.

## Backups

Supabase free projects pause after a week with no visits and keep daily backups only on paid plans.
For peace of mind: Supabase → **Table Editor** → each table → **Export to CSV** once a month,
or upgrade to the Pro plan ($25/month) for daily backups and no pausing.
