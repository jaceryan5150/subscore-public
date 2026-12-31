/**
 * Contract Routes
 * API endpoints for contract management
 */

import { Router } from "express";
import multer from "multer";
import { requireAuth } from "../../middleware/auth";
import { uploadLimiter, analysisLimiter } from "../../middleware/rateLimiter";
import * as contractController from "./contractController";

const router = Router();

// Configure multer for memory storage
const upload = multer({
  storage: multer.memoryStorage(),
  limits: {
    fileSize: 10 * 1024 * 1024, // 10MB max
  },
  fileFilter: (_req, file, cb) => {
    // Validate mime type
    const allowedMimeTypes = [
      "application/pdf",
      "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
      "application/msword",
    ];

    if (allowedMimeTypes.includes(file.mimetype)) {
      cb(null, true);
    } else {
      cb(new Error("Invalid file type. Only PDF and DOCX files are allowed."));
    }
  },
});

// All routes require authentication
router.use(requireAuth);

// Upload contract
router.post(
  "/",
  uploadLimiter,
  upload.single("file"),
  contractController.uploadContract
);

// List contracts
router.get("/", contractController.listContracts);

// Get single contract
router.get("/:id", contractController.getContract);

// Update contract (link to project, etc.)
router.patch("/:id", contractController.updateContract);

// Delete contract
router.delete("/:id", contractController.deleteContract);

// Get jobs for a contract
router.get("/:id/jobs", contractController.getContractJobs);

// Trigger analysis
router.post(
  "/:id/analyze",
  analysisLimiter,
  contractController.analyzeContract
);

export default router;
