# UniPool Admin Panel: guide

The mobile app is already set up for an admin web panel. The panel is a
normal website that uses the **Firebase JavaScript SDK** with the same
Firebase project (`unipool-f3fa8`). No new server is needed: the Firestore
security rules already give admins the extra access.

## 1. Make someone an admin

Only you can do this, from the Firebase Console (the app cannot):

1. Firebase Console > Authentication: copy the admin's **User UID**
   (create an email/password account for the admin first if needed).
2. Firestore Database > Data > **Start collection** `admins`.
3. Document ID = that UID. Add a field, for example `name: "Aayan"`.

From now on `isAdmin()` in the rules is true for that account.

## 2. Connect the website to Firebase

Firebase Console > Project settings > Your apps > **Add app > Web**. It gives
a `firebaseConfig` object. Then in the website:

```js
import { initializeApp } from "firebase/app";
import { getAuth, signInWithEmailAndPassword } from "firebase/auth";
import { getFirestore } from "firebase/firestore";

const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getFirestore(app);
await signInWithEmailAndPassword(auth, email, password);
// Check admins/{uid} exists, otherwise show "Not an admin".
```

## 3. Data the panel works with

| Collection | What it is | Admin can |
|---|---|---|
| `users/{uid}` | Profile: `name, email, isDriver, vehicle, gender, university, photo (base64), isVerified (uni email), idVerified, status, statusNote, deleted` | read all, set `idVerified`, `status`, `statusNote` |
| `users/{uid}/private/contact` | `{phone}` | read |
| `users/{uid}/private/payout` | driver wallet `{method, number, title}` | read |
| `verifications/{uid}` | ID request: `name, email, isDriver, vehicle, cnicNumber, cnicFront, cnicBack, licence, studentCard (base64 JPEG), status, note, submittedAt` | read, approve / reject |
| `vehicles/{uid}_{bike|car}` | Driver's vehicle: `uid, ownerName, type, model, plate ('LEA-1234'), cardPhoto (registration card, base64 JPEG), status ('pending'/'approved'/'rejected'), note, submittedAt` | read, approve (also writes `users.{bike|car}` and `users.vehicle`), reject with note |
| `appeals/{uid}` | Review request from a suspended user: `uid, name, email, message, status ('pending'/'accepted'/'rejected'), note, createdAt` | read, accept (sets `users.status = 'active'`), reject with note |
| `reports/{id}` | `from, fromName, against, againstName, reason, details, bookingId, status ('open'/'reviewing'/'closed'), createdAt` | read, update, delete |
| `rides/{id}` | `driverId, driverName, from, to, route, time, departAt, vehicle, seatsLeft, seatsTotal, pricePerSeat, prefs, status ('open'/'cancelled'), cancelReason, createdAt` | read, cancel, delete |
| `bookings/{rideId}_{riderUid}` | `rideId, driverId, driverName, passengerId, passengerName, route, time, departAt, pricePerSeat, status, cancelledBy, cancelReason, payMethod, payStatus ('unpaid'/'sent'/'paid'/'refunded'), paidAt, refundedAt` | read, update, delete |
| `bookings/{id}/messages/{id}` | chat `from, text, at, read` | read (for reports), delete |
| `reviews/{bookingId}_{fromUid}` | `from, fromName, to, stars, comment, createdAt` | read, delete |
| `config/app` | `announcement` (text), `announcementLevel` ('info'/'warning') | write |
| `admins/{uid}` | who is admin | console only |

Images are base64 JPEG strings. Show them with
`<img src="data:image/jpeg;base64,${value}">`.

## 4. Admin actions (what the app does with them)

**Approve ID verification**
```js
await updateDoc(doc(db, "verifications", uid), { status: "approved", note: "" });
await updateDoc(doc(db, "users", uid), { idVerified: true });
```
The user sees "Verified by UniPool" in Profile, and a shield badge next to
their name on rides.

**Reject ID verification**
```js
await updateDoc(doc(db, "verifications", uid), {
  status: "rejected", note: "CNIC photo is blurry",
});
```
The user sees the note and can send new photos.

**Suspend / unsuspend an account**
```js
await updateDoc(doc(db, "users", uid), {
  status: "suspended", statusNote: "Multiple no-show reports",
});
// unsuspend: { status: "active", statusNote: "" }
```
A suspended user sees an "Account suspended" screen the next time the app
opens, and the rules block them from posting rides or booking seats.

**Handle a report**
```js
await updateDoc(doc(db, "reports", reportId), { status: "closed" });
```
Open the related chat with `bookings/{bookingId}/messages` if needed.

**Cancel a ride** (for example, unsafe)
```js
await updateDoc(doc(db, "rides", rideId), {
  status: "cancelled", cancelReason: "Removed by UniPool team",
});
```

**Remove a review**: `deleteDoc(doc(db, "reviews", reviewId))`.

**Announcement to everyone** (shows on Home in the app)
```js
await setDoc(doc(db, "config", "app"), {
  announcement: "Campus closed on Friday. No rides needed.",
  announcementLevel: "info",   // or "warning"
}, { merge: true });
// remove: { announcement: "" }
```

### Vehicle verification

A driver can only post a ride from a vehicle the admin approved. The app sends
the model, number plate and a photo of the registration card; Firestore rules
refuse a ride unless `vehicles/{uid}_{type}` is `approved` and its plate matches
the ride's `vehiclePlate`. Users cannot write `bike`, `car` or `vehicle` on their
own profile; only the approve action does.

```js
await updateDoc(doc(db, "vehicles", id), { status: "approved", note: "" });
await updateDoc(doc(db, "users", uid), { [type]: model, vehicle: model });
```

### Suspension lock and review requests

When `users/{uid}.status` becomes `suspended`, the app closes straight away and
shows a locked screen. The only thing the user can do there is send a review
request (`appeals/{uid}`). Rules also block rides, bookings, chat, live location
and reviews for suspended accounts. Accepting the request sets the user back to
`active`, and the app opens again by itself; rejecting keeps it locked and shows
the admin's note.

## 5. Suggested pages for the panel

1. **Login** (admin only)
2. **Dashboard**: counts of users, drivers, rides today, open reports, pending
   verifications (use `getCountFromServer`)
3. **Verifications**: list `where("status","==","pending")`, show photos,
   Approve / Reject
4. **Users**: search by name / email, view profile, rides, bookings, reports,
   Suspend / Unsuspend
5. **Rides**: list with filters (date, status), cancel
6. **Reports**: open / reviewing / closed, link to user and chat
7. **Reviews**: delete abusive ones
8. **Announcements**: edit `config/app`
