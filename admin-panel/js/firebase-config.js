// UniPool: Firebase setup for the website (same project as the mobile app).
// These values are public identifiers, not secrets. Security comes from the
// Firestore rules: only accounts listed in `admins/{uid}` get admin access.

import { initializeApp } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-app.js";
import { getAuth } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-auth.js";
import { getFirestore } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-firestore.js";

const firebaseConfig = {
  apiKey: "AIzaSyDpsz4uHp-P5pHduW3wqzEvWD0R1DKKyk8",
  authDomain: "unipool-f3fa8.firebaseapp.com",
  projectId: "unipool-f3fa8",
  storageBucket: "unipool-f3fa8.firebasestorage.app",
  messagingSenderId: "268598236988",
  appId: "1:268598236988:web:a35dd131eef9ac42133039",
};

export const app = initializeApp(firebaseConfig);
export const auth = getAuth(app);
export const db = getFirestore(app);
