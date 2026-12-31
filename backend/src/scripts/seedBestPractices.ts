/**
 * Seed script for IndustryBestPractice table
 * Run with: npx ts-node src/scripts/seedBestPractices.ts
 */

import prisma from "../db/client";

interface BestPracticeSeed {
    clauseType: string;
    subType?: string;
    riskPattern?: string;
    practiceType: string;
    searchPattern?: string;
    safeReplacement?: string;
    stretchReplacement?: string;
    talkingPoints: string[];
    rationale: string;
    source: string;
}

const bestPractices: BestPracticeSeed[] = [
    // Indemnification
    {
        clauseType: "indemnification",
        riskPattern: "one-sided-indemnity",
        practiceType: "surgical_edit",
        searchPattern: "shall indemnify.+for all claims",
        safeReplacement: "Contractor's indemnification obligation shall not extend to claims arising from Owner's sole negligence or willful misconduct.",
        stretchReplacement: "Each party shall indemnify, defend, and hold harmless the other party from claims arising from the indemnifying party's negligence or willful misconduct.",
        talkingPoints: [
            "Mutual indemnification is industry standard",
            "One-sided indemnity creates unbalanced risk allocation",
            "Carve-out for owner's own negligence is standard practice"
        ],
        rationale: "Indemnification obligations should be mutual and proportional. One-sided indemnity clauses unfairly shift all risk to one party.",
        source: "expert_curated",
    },
    {
        clauseType: "indemnification",
        riskPattern: "uncapped-indemnity",
        practiceType: "negotiation_point",
        talkingPoints: [
            "Cap indemnification at insurance limits",
            "Tie to limitation of liability provisions",
            "Exception for gross negligence is reasonable"
        ],
        rationale: "Unlimited indemnification creates unbounded liability exposure. Consider tying to insurance or overall liability cap.",
        source: "expert_curated",
    },

    // Limitation of Liability
    {
        clauseType: "limitation_of_liability",
        riskPattern: "no-consequential-waiver",
        practiceType: "surgical_edit",
        searchPattern: "liable for.+(consequential|incidental|punitive)",
        safeReplacement: "Neither party shall be liable for indirect, incidental, special, consequential, or punitive damages.",
        stretchReplacement: "Neither party shall be liable for indirect damages, except for: (a) breach of confidentiality, (b) intellectual property infringement, (c) indemnification obligations.",
        talkingPoints: [
            "Mutual waiver of consequential damages is standard",
            "Standard carve-outs should include IP, confidentiality, and indemnity",
        ],
        rationale: "Consequential damages waiver should be mutual with standard exceptions for intentional breaches.",
        source: "expert_curated",
    },
    {
        clauseType: "limitation_of_liability",
        riskPattern: "low-liability-cap",
        practiceType: "negotiation_point",
        talkingPoints: [
            "Liability cap should be at least equal to contract value",
            "Consider 12-month rolling period for recurring contracts",
            "Insurance-backed minimum is reasonable",
        ],
        rationale: "Standard liability cap is 12 months of fees or total contract value with exclusions for insurance-covered claims.",
        source: "expert_curated",
    },

    // Termination
    {
        clauseType: "termination",
        riskPattern: "termination-for-convenience-no-compensation",
        practiceType: "surgical_edit",
        safeReplacement: "In the event of termination for convenience, terminating party shall pay for all work performed through termination date.",
        stretchReplacement: "In the event of termination for convenience, terminating party shall compensate for: (a) work performed, (b) reasonable demobilization costs, (c) non-cancellable commitments made prior to notice.",
        talkingPoints: [
            "Termination for convenience should include compensation",
            "Require reasonable notice period (30-60 days)",
            "Payment for work-in-progress is standard",
        ],
        rationale: "Termination for convenience without compensation unfairly penalizes the non-terminating party for sunk costs.",
        source: "expert_curated",
    },
    {
        clauseType: "termination",
        riskPattern: "no-cure-period",
        practiceType: "surgical_edit",
        searchPattern: "terminate immediately upon breach",
        safeReplacement: "may terminate if breach is not cured within 30 days of written notice",
        stretchReplacement: "may terminate for material breach only after (a) written notice specifying breach, (b) failure to cure within 30 days (10 days for payment defaults), and (c) determination that breach is material",
        talkingPoints: [
            "Cure period allows for good-faith resolution",
            "30 days standard for general breaches",
            "10 days appropriate for payment defaults",
        ],
        rationale: "Immediate termination without cure period prevents resolution of minor issues and creates disproportionate consequences.",
        source: "expert_curated",
    },

    // Payment Terms
    {
        clauseType: "payment",
        riskPattern: "pay-when-paid",
        practiceType: "surgical_edit",
        searchPattern: "paid.+after.+Owner pays",
        safeReplacement: "Contractor shall pay within 30 days after receipt of payment from Owner, or within 90 days after proper invoice, whichever is earlier.",
        stretchReplacement: "Payment due within 45 days of proper invoice submission regardless of Owner payment status, except for disputed amounts.",
        talkingPoints: [
            "Pay-when-paid shifts owner's credit risk to subcontractor",
            "Backstop date protects against indefinite delays",
            "90 days is maximum reasonable payment timeline",
        ],
        rationale: "Pure pay-when-paid clauses can result in indefinite payment delays. Include a backstop timeline for certainty.",
        source: "expert_curated",
    },

    // Insurance
    {
        clauseType: "insurance",
        riskPattern: "excessive-insurance-requirements",
        practiceType: "negotiation_point",
        talkingPoints: [
            "Insurance limits should match project scope and risk",
            "Additional insured status should be proportional to negligence",
            "Consider blanket additional insured endorsement",
        ],
        rationale: "Insurance requirements should be proportionate to project risk. Excessive requirements increase costs without commensurate benefit.",
        source: "expert_curated",
    },

    // Warranty
    {
        clauseType: "warranty",
        riskPattern: "warranty-without-remedies",
        practiceType: "surgical_edit",
        safeReplacement: "Contractor's sole obligation for warranty claims shall be repair or replacement of defective work at Contractor's option.",
        stretchReplacement: "Contractor warrants work for 2 years from Substantial Completion. Warranty limited to repair or replacement; excluding consequential damages. This warranty is in addition to manufacturer warranties.",
        talkingPoints: [
            "Define specific warranty duration (1-2 years standard)",
            "Limit remedies to repair/replacement",
            "Exclude consequential damages from warranty claims",
        ],
        rationale: "Warranties should have clear duration, scope, and remedies to prevent unlimited exposure.",
        source: "expert_curated",
    },

    // Dispute Resolution
    {
        clauseType: "dispute_resolution",
        riskPattern: "mandatory-arbitration-unfavorable-venue",
        practiceType: "negotiation_point",
        talkingPoints: [
            "Require good-faith negotiation before formal proceedings",
            "Consider non-binding mediation as intermediate step",
            "Neutral venue or project site for proceedings",
            "Single arbitrator with industry experience",
        ],
        rationale: "Multi-step dispute resolution often achieves faster, cheaper resolution than immediate litigation or arbitration.",
        source: "expert_curated",
    },

    // Force Majeure
    {
        clauseType: "force_majeure",
        riskPattern: "narrow-force-majeure",
        practiceType: "surgical_edit",
        safeReplacement: "Force majeure includes: acts of God, war, terrorism, natural disasters, epidemics or pandemics, government orders, strikes, and supply chain disruptions beyond reasonable planning.",
        stretchReplacement: "Force majeure events include any cause beyond the reasonable control of the affected party, including but not limited to: natural disasters, pandemics, government actions, cyberattacks, supply chain disruptions, and labor disputes not caused by the affected party.",
        talkingPoints: [
            "Modern force majeure should include pandemics",
            "Supply chain disruptions are increasingly relevant",
            "Cyberattacks from nation-states are force majeure",
        ],
        rationale: "Force majeure definitions should reflect modern risks including pandemics, cyber events, and global supply chain disruptions.",
        source: "expert_curated",
    },

    // Change Orders
    {
        clauseType: "change_order",
        riskPattern: "undefined-pricing-methodology",
        practiceType: "surgical_edit",
        safeReplacement: "Change order pricing: (a) labor at agreed rates plus 15% overhead and 10% profit; (b) materials at cost plus 10%; (c) equipment at Blue Book rates.",
        stretchReplacement: "Change order pricing per agreed schedule of values. Time extension for changes affecting critical path. Disputed changes performed under protest with audit rights preserved.",
        talkingPoints: [
            "Pre-agreed pricing methodology prevents disputes",
            "Standard overhead is 10-15%, profit 5-10%",
            "Time extension should accompany scope changes",
        ],
        rationale: "Undefined change order pricing leads to disputes. Pre-agreed methodology creates predictable outcomes.",
        source: "expert_curated",
    },
];

async function seedBestPractices(): Promise<void> {
    console.log("[Seed] Starting IndustryBestPractice seeding...");

    let created = 0;
    let skipped = 0;

    for (const practice of bestPractices) {
        // Check if already exists
        const existing = await prisma.industryBestPractice.findFirst({
            where: {
                clauseType: practice.clauseType,
                riskPattern: practice.riskPattern || null,
                practiceType: practice.practiceType,
            },
        });

        if (existing) {
            console.log(`[Seed] Skipping duplicate: ${practice.clauseType}/${practice.riskPattern}`);
            skipped++;
            continue;
        }

        await prisma.industryBestPractice.create({
            data: {
                clauseType: practice.clauseType,
                subType: practice.subType,
                riskPattern: practice.riskPattern,
                practiceType: practice.practiceType,
                searchPattern: practice.searchPattern,
                safeReplacement: practice.safeReplacement,
                stretchReplacement: practice.stretchReplacement,
                talkingPoints: practice.talkingPoints,
                rationale: practice.rationale,
                source: practice.source,
                status: "active",
            },
        });

        console.log(`[Seed] Created: ${practice.clauseType}/${practice.riskPattern || practice.practiceType}`);
        created++;
    }

    console.log(`[Seed] Complete: ${created} created, ${skipped} skipped`);
}

// Run if called directly
seedBestPractices()
    .then(async () => {
        console.log("[Seed] Done!");
        await prisma.$disconnect();
        process.exit(0);
    })
    .catch(async (error) => {
        console.error("[Seed] Error:", error);
        await prisma.$disconnect();
        process.exit(1);
    });
