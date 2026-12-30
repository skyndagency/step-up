import React from "react";
import { createRoot } from "react-dom/client";
import App from "./App.jsx";
import { FeedbackHost } from "./components/feedback.jsx";
import { PwaBar } from "./components/Pwa.jsx";
import { installCursorGlow } from "./lib/cursor.js";
import { installButtonTouch } from "./lib/boutons.js";

window.SU.ready().then(() => {
  installCursorGlow();
  installButtonTouch();
  createRoot(document.getElementById("root")).render(<React.StrictMode><App /><FeedbackHost /><PwaBar /></React.StrictMode>);
});
