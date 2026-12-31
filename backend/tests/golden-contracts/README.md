# Golden Contracts - Backtesting Suite

## Purpose

Golden contracts are a set of **realistic, fictional construction subcontracts** with **manually verified expected outputs**. They serve as:

1. **Regression tests** - Ensure analysis accuracy doesn't degrade over time
2. **Confidence building** - Validate that the LLM and rules produce correct results
3. **Benchmarking** - Measure improvements when tweaking prompts or rulesets
4. **Shadow testing** - A/B test new rulesets before deployment

## Directory Structure

```
golden-contracts/
├── contracts/           # Source contract files (TXT or PDF)
│   ├── contract-001-electrical-tx.txt
│   ├── contract-002-hvac-wa.txt
│   ├── contract-003-concrete-ca.txt
│   └── contract-004-roofing-tn.txt
├── expected/            # Manual analysis - expected outputs
│   ├── TEMPLATE-expected.json
│   ├── contract-001-electrical-tx-expected.json
│   ├── contract-002-hvac-wa-expected.json
│   ├── contract-003-concrete-ca-expected.json
│   └── contract-004-roofing-tn-expected.json
└── README.md           # This file
```

## Current Contracts (Week 1 Sprint - Day 1-2)

| File | Trade | State | Status |
|------|-------|-------|--------|
| `contract-001-electrical-tx.txt` | Electrical | Texas | ⚠️ Needs manual analysis |
| `contract-002-hvac-wa.txt` | HVAC | Washington | ⚠️ Needs manual analysis |
| `contract-003-concrete-ca.txt` | Concrete | California | ⚠️ Needs manual analysis |
| `contract-004-roofing-tn.txt` | Roofing | Tennessee | ⚠️ Needs manual analysis |

## How to Manually Analyze a Contract

### Step 1: Read the Contract

Open the contract file in `contracts/` and read it thoroughly. Pay attention to:
- Payment terms (pay-when-paid, retainage, progress payment terms)
- Indemnification clauses (broad vs. limited indemnity)
- Termination rights (for convenience vs. cause only)
- Delay/disruption remedies (no-damages-for-delay clauses)
- Insurance requirements
- Dispute resolution (arbitration, litigation, waiver of jury trial)
- Warranty obligations
- Change order procedures

### Step 2: Identify High-Risk Clauses

Mark clauses that would be concerning to a subcontractor:
- **High Risk**: Likely to cause financial harm or legal exposure (e.g., broad indemnity, pay-when-paid, no delay damages)
- **Medium Risk**: Unfavorable but manageable (e.g., 10% retainage, standard warranty)
- **Low Risk**: Typical industry standard or favorable to sub

### Step 3: Assign Overall Risk Score

Using your judgment, assign an overall risk score (0-100):
- **0-30**: Low risk - subcontractor-friendly, fair terms
- **31-60**: Medium risk - typical industry terms with some unfavorable clauses
- **61-100**: High risk - heavily one-sided, multiple unfavorable clauses

### Step 4: Fill in Expected JSON

Open the corresponding file in `expected/` (e.g., `contract-001-electrical-tx-expected.json`) and fill in:

```json
{
  "expectedOverallRiskScore": 72,
  "expectedOverallRiskLevel": "high",
  "acceptableRiskScoreRange": {
    "min": 62,
    "max": 82,
    "comment": "±10 points is acceptable given LLM variability"
  },
  "expectedHighRiskClauses": {
    "minCount": 3,
    "clauseTypes": ["payment", "indemnity", "termination"],
    "comment": "Must detect pay-when-paid, broad indemnity, and termination for convenience"
  },
  "expectedClauseTypes": {
    "mustDetect": ["payment", "indemnity", "warranty", "termination", "dispute_resolution", "insurance"],
    "comment": "These clause types MUST be identified"
  },
  "keyRiskFactors": [
    "Pay-when-paid clause (Article 3.2)",
    "Broad indemnification to fullest extent permitted by law (Article 8)",
    "No compensation for delays (Article 4.3)",
    "Termination for convenience with limited payment (Article 11)"
  ],
  "notes": "Very one-sided contract favoring GC. Multiple high-risk clauses that shift financial and legal risk to subcontractor."
}
```

## How to Run Backtests (Coming in Week 1 Day 3-4)

Once the backtest script is built, you'll run:

```bash
npm run backtest
```

This will:
1. Load all contracts from `contracts/`
2. Run the full analysis pipeline on each
3. Compare actual results vs expected results in `expected/`
4. Generate a pass/fail report

**Pass criteria:**
- Overall risk score within ±10 points of expected
- All `mustDetect` clause types identified
- High-risk clause count meets or exceeds `minCount`

**Example output:**
```
Running backtest on 4 golden contracts...

✓ contract-001-electrical-tx.txt: PASS
  Risk score: 75 (expected 72 ±10) ✓
  High-risk clauses: 4 detected (min 3 required) ✓
  Must-detect types: 6/6 found ✓

✗ contract-002-hvac-wa.txt: FAIL
  Risk score: 42 (expected 65 ±10) ✗ (difference: -23)
  High-risk clauses: 1 detected (min 2 required) ✗
  Must-detect types: 5/6 found ✗ (missing: dispute_resolution)

...

Summary:
- Pass rate: 3/4 (75%)
- Avg risk score error: ±7 points
- High-risk detection: 85% recall
```

## Next Steps

### Week 1 Day 1-2 (Current)
- [x] Create directory structure
- [x] Add 4 contract files
- [x] Create expected JSON template
- [ ] **TODO: Manually analyze contracts 1-2**
- [ ] Fill in expected JSON for contracts 1-2

### Week 1 Day 3-4
- [ ] Build `scripts/backtest.ts`
- [ ] Run initial backtest
- [ ] Iterate on prompts/rules if pass rate < 80%

### Week 1 Day 5
- [ ] Build `scripts/shadow-run.ts` for A/B testing rulesets
- [ ] Document shadow run usage

## FAQ

**Q: Why TXT files instead of PDFs?**
A: TXT files are easier to read and edit for mock contracts. The system supports both formats.

**Q: How many contracts do we need?**
A: Start with 4-10. Add more as you encounter edge cases or new contract types.

**Q: Can I use real customer contracts?**
A: Only with permission and after redacting sensitive information. Mock contracts are safer for testing.

**Q: What if the LLM gives slightly different results each time?**
A: That's why we use ±10 point tolerance for risk scores. If results vary wildly (>20 points), that's a sign the prompt needs tuning.

**Q: Should I analyze all contracts myself?**
A: Ideally, have a construction-law expert analyze 1-2 to establish baseline quality. Then you can analyze the rest using those examples as a guide.

## Version History

- **2025-11-23**: Initial setup with 4 mock subcontracts (Electrical, HVAC, Concrete, Roofing)
