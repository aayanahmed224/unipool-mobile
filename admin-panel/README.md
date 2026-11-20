# UniPool Website (Web Technologies project)

The web side of **UniPool**, a university ride-sharing app. It has two parts:

| Page | File | What it is |
|---|---|---|
| Landing page | `index.html` | Presents the app: features, how it works, real screenshots, technology |
| Admin panel | `admin.html` | Live dashboard for the UniPool team to manage the app |

Both use the **same Firebase project** as the Android app, so everything is
live: a ride posted on the phone appears in the admin panel instantly.

## Technologies

- **HTML5**: semantic layout, `<dialog>`, forms, accessibility labels
- **CSS3**: custom properties (design tokens), Grid and Flexbox, light / dark
  theme, `prefers-color-scheme`, `color-mix()`, responsive breakpoints,
  transitions and keyframe animations, `prefers-reduced-motion`
- **JavaScript (ES modules)**: hash-based routing, DOM rendering, events,
  Promises / async-await, `IntersectionObserver`, `localStorage`, Blob + CSV
  export, Clipboard API
- **Firebase Web SDK**: Authentication (email/password + Google) and Cloud
  Firestore real-time listeners (`onSnapshot`)
- **Chart.js**: dashboard charts
- **Security**: Firestore Security Rules decide who is an admin (`admins/{uid}`);
  all user text is escaped before it is shown (no XSS)

## Admin panel features

1. **Login**: email + password or Google. Non-admins see their UID and how to
   be added.
2. **Dashboard**: live KPIs (members, upcoming rides, bookings, confirmed
   payments, average rating, pending ID checks, open reports, refunds due,
   suspended accounts), activity chart for the last 14 days, bike vs car
   chart, payment status chart, latest rides.
3. **ID verification**: view CNIC front / back, licence and student card
   (click to zoom), approve (gives the in-app "ID verified" badge) or reject
   with a note the user sees.
4. **Users**: search, filter (drivers, riders, verified, suspended), profile
   drawer with phone, wallet, vehicles, rating, rides, bookings, reviews and
   reports; suspend / unsuspend; give or remove the ID badge; export CSV.
5. **Rides**: upcoming / completed / cancelled, bike / car filter, search;
   ride drawer with riders and map links; cancel with a reason or delete;
   export CSV.
6. **Bookings & payments**: awaiting driver confirmation, refunds due, paid,
   cancelled; booking drawer with the full chat; export CSV.
7. **Reports**: open / reviewing / closed, read the trip chat, change status,
   suspend the reported user in one click.
8. **Reviews**: filter low / high ratings, remove abusive reviews.
9. **Announcements**: publish an info or warning banner that appears on every
   user's Home screen in the app, with a live preview.
10. **Light / dark mode**, mobile-friendly sidebar, live updates everywhere.

## Run it

ES modules need a web server (opening the file directly will not work).

```bash
cd admin-panel
python -m http.server 5500
```

Then open <http://localhost:5500> (landing page) or
<http://localhost:5500/admin.html> (admin panel).

Any static host works too (GitHub Pages, Firebase Hosting, Netlify,
Cloudflare Pages). If you host it on a new domain, add that domain in
Firebase Console > Authentication > Settings > Authorized domains so login
works.

## Make an account an admin

1. Sign in on `admin.html`. If you are not an admin yet, the page shows your
   **UID** with a Copy button.
2. Firebase Console > Firestore Database > Data > **Start collection**
   `admins` > Document ID = that UID > add a field like `name: "Your name"`.
3. Reload the admin panel.

## Files

```
admin-panel/
├── index.html            Landing page
├── admin.html            Admin panel
├── css/style.css         Shared styles (light + dark)
├── js/firebase-config.js Firebase project config (public identifiers)
├── js/admin.js           Admin panel logic
└── assets/               Logo and app screenshots
```

The Firestore data model is described in `../docs/ADMIN_PANEL.md`.
