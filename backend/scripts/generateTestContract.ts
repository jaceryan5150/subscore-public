/**
 * Generate Test Contract
 * Creates a sample construction contract DOCX for testing
 */

import { Document, Packer, Paragraph, TextRun, HeadingLevel } from "docx";
import * as fs from "fs";
import * as path from "path";

async function generateTestContract() {
  const doc = new Document({
    sections: [
      {
        children: [
          new Paragraph({
            text: "CONSTRUCTION SUBCONTRACT AGREEMENT",
            heading: HeadingLevel.TITLE,
            spacing: { after: 400 },
          }),

          new Paragraph({
            text: "1. SCOPE OF WORK",
            heading: HeadingLevel.HEADING_1,
            spacing: { before: 400, after: 200 },
          }),
          new Paragraph({
            children: [
              new TextRun({
                text: "The Subcontractor agrees to furnish all labor, materials, equipment, tools, and services necessary to complete the work as described in the attached specifications and drawings. The work includes foundation preparation, concrete pouring, and finishing for the residential building project located at 123 Main Street.",
              }),
            ],
            spacing: { after: 200 },
          }),

          new Paragraph({
            text: "2. CONTRACT PRICE",
            heading: HeadingLevel.HEADING_1,
            spacing: { before: 400, after: 200 },
          }),
          new Paragraph({
            children: [
              new TextRun({
                text: "The total contract price is $150,000 USD (One Hundred Fifty Thousand Dollars). Payment shall be made in progress payments as work is completed and approved by the General Contractor. Final payment of 10% shall be withheld until final completion and acceptance of all work.",
              }),
            ],
            spacing: { after: 200 },
          }),

          new Paragraph({
            text: "3. SCHEDULE",
            heading: HeadingLevel.HEADING_1,
            spacing: { before: 400, after: 200 },
          }),
          new Paragraph({
            children: [
              new TextRun({
                text: "Work shall commence within five (5) days of receiving written notice to proceed and shall be substantially complete within sixty (60) calendar days thereafter. Time is of the essence in this contract. Liquidated damages of $500 per day shall apply for delays beyond the completion date unless caused by force majeure or changes ordered by the General Contractor.",
              }),
            ],
            spacing: { after: 200 },
          }),

          new Paragraph({
            text: "4. INSURANCE AND INDEMNIFICATION",
            heading: HeadingLevel.HEADING_1,
            spacing: { before: 400, after: 200 },
          }),
          new Paragraph({
            children: [
              new TextRun({
                text: "Subcontractor shall maintain commercial general liability insurance with minimum limits of $2,000,000 per occurrence and $4,000,000 aggregate. Subcontractor shall indemnify and hold harmless the General Contractor from all claims, damages, losses, and expenses arising out of Subcontractor's performance of the work, except to the extent caused by the sole negligence of the General Contractor.",
              }),
            ],
            spacing: { after: 200 },
          }),

          new Paragraph({
            text: "5. WARRANTY",
            heading: HeadingLevel.HEADING_1,
            spacing: { before: 400, after: 200 },
          }),
          new Paragraph({
            children: [
              new TextRun({
                text: "Subcontractor warrants that all work shall be performed in a workmanlike manner and in accordance with applicable building codes and industry standards. Subcontractor shall correct any defects in materials or workmanship that appear within one (1) year from the date of substantial completion at no additional cost to the General Contractor.",
              }),
            ],
            spacing: { after: 200 },
          }),

          new Paragraph({
            text: "6. PAYMENT TERMS",
            heading: HeadingLevel.HEADING_1,
            spacing: { before: 400, after: 200 },
          }),
          new Paragraph({
            children: [
              new TextRun({
                text: "Progress payments shall be made monthly based on work completed. Each payment request must be submitted with supporting documentation including lien waivers from suppliers and subcontractors. Payment shall be made within thirty (30) days of approval of each payment application, less retainage of ten percent (10%).",
              }),
            ],
            spacing: { after: 200 },
          }),

          new Paragraph({
            text: "7. TERMINATION",
            heading: HeadingLevel.HEADING_1,
            spacing: { before: 400, after: 200 },
          }),
          new Paragraph({
            children: [
              new TextRun({
                text: "Either party may terminate this agreement for cause upon seven (7) days written notice if the other party fails to cure a material breach. The General Contractor may terminate for convenience upon fourteen (14) days written notice, in which case Subcontractor shall be paid for work completed to date plus reasonable demobilization costs.",
              }),
            ],
            spacing: { after: 200 },
          }),

          new Paragraph({
            text: "8. CHANGE ORDERS",
            heading: HeadingLevel.HEADING_1,
            spacing: { before: 400, after: 200 },
          }),
          new Paragraph({
            children: [
              new TextRun({
                text: "No changes to the scope of work or contract price shall be valid unless documented in a written change order signed by both parties. Subcontractor shall not proceed with any changes without a fully executed change order. Claims for additional compensation must be submitted within five (5) days of the event giving rise to the claim.",
              }),
            ],
            spacing: { after: 200 },
          }),

          new Paragraph({
            text: "9. DISPUTE RESOLUTION",
            heading: HeadingLevel.HEADING_1,
            spacing: { before: 400, after: 200 },
          }),
          new Paragraph({
            children: [
              new TextRun({
                text: "Any disputes arising under this agreement shall first be submitted to mediation. If mediation is unsuccessful, the dispute shall be resolved through binding arbitration in accordance with the Construction Industry Arbitration Rules of the American Arbitration Association. The prevailing party shall be entitled to recover reasonable attorney's fees and costs.",
              }),
            ],
            spacing: { after: 400 },
          }),

          new Paragraph({
            text: "EXECUTED this 15th day of January, 2024",
            spacing: { before: 400, after: 200 },
          }),
          new Paragraph({
            text: "General Contractor: ABC Construction Inc.",
            spacing: { after: 100 },
          }),
          new Paragraph({
            text: "Subcontractor: XYZ Concrete Works LLC",
            spacing: { after: 100 },
          }),
        ],
      },
    ],
  });

  const buffer = await Packer.toBuffer(doc);

  // Save to storage directory
  const storageDir = path.join(__dirname, "..", "storage", "uploads");
  const fileName = "test-construction-contract.docx";
  const filePath = path.join(storageDir, fileName);

  // Ensure directory exists
  if (!fs.existsSync(storageDir)) {
    fs.mkdirSync(storageDir, { recursive: true });
  }

  fs.writeFileSync(filePath, buffer);
  console.log(`Test contract created: ${filePath}`);
  console.log(`File size: ${buffer.length} bytes`);
}

generateTestContract().catch(console.error);
