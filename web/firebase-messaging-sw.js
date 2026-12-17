importScripts("https://www.gstatic.com/firebasejs/11.9.1/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/11.9.1/firebase-messaging-compat.js");

firebase.initializeApp({
  apiKey: "AIzaSyCHaKlagyR-8805HYw6ehsM2Lv469FGnoY",
  authDomain: "ispilolite.firebaseapp.com",
  projectId: "ispilolite",
  storageBucket: "ispilolite.firebasestorage.app",
  messagingSenderId: "254317667863",
  appId: "1:254317667863:web:196ea7b71c9d45e7a2de52",
  measurementId: "G-4GFFXNDX7W"
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const title = payload.notification?.title || "Ispilo";
  const options = {
    body: payload.notification?.body || "You have a new update on Ispilo.",
    icon: "/icons/Icon-192.png",
    data: payload.data || {}
  };
  self.registration.showNotification(title, options);
});
