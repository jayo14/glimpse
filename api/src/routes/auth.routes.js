import { Router } from "express";
import {
  register,
  login,
  guestLogin,
  logout,
  refresh,
  googleSignIn,
  verifyEmail,
  resendVerification,
  forgotPassword,
  resetPassword
} from "../controllers/auth.controller.js";
import { requireAuth } from "../middleware/auth.middleware.js";

const router = Router();

// Public routes (no token required)
router.post("/register", register);
router.post("/verify-email", verifyEmail);
router.post("/resend-verification", resendVerification);
router.post("/google-sign-in", googleSignIn);
router.post("/login", login);
router.post("/guest", guestLogin);
router.post("/refresh", refresh);
router.post("/forgot-password", forgotPassword);
// The recovery access token is posted in the body (from the email link), so
// this endpoint cannot require a Bearer header. Supabase validates the token.
router.post("/reset-password", resetPassword);

// Protected routes (Bearer token required)
router.post("/logout", requireAuth, logout);

export default router;
