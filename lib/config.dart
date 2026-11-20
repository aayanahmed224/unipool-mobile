/// Cloudflare Worker ka address (cloudflare/worker.js deploy karne ke baad
/// milta hai), e.g. `https://unipool-push.your-name.workers.dev`
///
/// Khaali ho to app asli push ki jagah 15-minute wala background check
/// istemal karti hai.
const String pushWorkerUrl = 'https://unipool-push.aayanahmed224.workers.dev';

/// Firebase > Authentication > Google > Web SDK configuration ka Web client ID
/// (public ID, password nahi). Native Google sign-in isi se ID token deta hai.
const String googleWebClientId =
    '268598236988-2subfitl9n3jqie2m8pvmsaimptr071b.apps.googleusercontent.com';
