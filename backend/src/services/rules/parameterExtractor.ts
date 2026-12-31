/**
 * Parameter Extractor
 * Accord Project-inspired regex-based extraction of structured data from clause text
 *
 * This provides a fast, deterministic fallback/validation for LLM extraction
 * Similar to Accord's CiceroMark grammar templates
 */

import type {
  MonetaryAmount,
  Duration,
  Percentage,
  PaymentParameters,
  LiquidatedDamagesParameters,
  InsuranceParameters,
  TerminationParameters,
  WarrantyParameters,
  ScheduleParameters,
  IndemnityParameters,
} from "@subscore/common";

// ========================================
// Base Value Extractors
// ========================================

/**
 * Extract monetary amounts from text
 * Matches patterns like: $1,000,000, $500, 1 million dollars, USD 50,000
 */
export function extractMonetaryAmounts(text: string): MonetaryAmount[] {
  const amounts: MonetaryAmount[] = [];
  const lowerText = text.toLowerCase();

  // Pattern: $1,234,567.89 or $1234567
  const dollarPattern = /\$\s*([\d,]+(?:\.\d{2})?)\s*(million|thousand|k|m)?/gi;
  let match: RegExpExecArray | null;
  while ((match = dollarPattern.exec(text)) !== null) {
    let value = parseFloat(match[1].replace(/,/g, ""));
    const multiplier = match[2]?.toLowerCase();
    if (multiplier === "million" || multiplier === "m") value *= 1000000;
    if (multiplier === "thousand" || multiplier === "k") value *= 1000;
    amounts.push({ value, currency: "USD", raw: match[0] });
  }

  // Pattern: X million dollars, X thousand dollars
  const wordPattern =
    /([\d,]+(?:\.\d+)?)\s*(million|hundred thousand|thousand)?\s*(?:dollars?|usd)/gi;
  while ((match = wordPattern.exec(text)) !== null) {
    const rawMatch = match[0]; // Capture for use in callback
    let value = parseFloat(match[1].replace(/,/g, ""));
    const multiplier = match[2]?.toLowerCase();
    if (multiplier === "million") value *= 1000000;
    if (multiplier === "hundred thousand") value *= 100000;
    if (multiplier === "thousand") value *= 1000;
    if (!amounts.find((a) => a.raw === rawMatch)) {
      amounts.push({ value, currency: "USD", raw: rawMatch });
    }
  }

  // Written amounts: "One Million Dollars", "Five Hundred Thousand"
  const writtenNumbers: Record<string, number> = {
    one: 1,
    two: 2,
    three: 3,
    four: 4,
    five: 5,
    six: 6,
    seven: 7,
    eight: 8,
    nine: 9,
    ten: 10,
    twenty: 20,
    thirty: 30,
    forty: 40,
    fifty: 50,
    hundred: 100,
    thousand: 1000,
    million: 1000000,
  };

  const writtenPattern =
    /(one|two|three|four|five|six|seven|eight|nine|ten)\s*(hundred)?\s*(thousand|million)?\s*(?:dollars?|usd)/gi;
  while ((match = writtenPattern.exec(lowerText)) !== null) {
    const base = writtenNumbers[match[1]] || 1;
    const hundreds = match[2] ? 100 : 1;
    const multiplier = writtenNumbers[match[3]] || 1;
    const value = base * hundreds * multiplier;
    amounts.push({ value, currency: "USD", raw: match[0] });
  }

  return amounts;
}

/**
 * Extract percentages from text
 * Matches patterns like: 10%, ten percent (10%), 0.5%
 */
export function extractPercentages(text: string): Percentage[] {
  const percentages: Percentage[] = [];

  // Pattern: 10% or 10 percent
  const numericPattern = /([\d.]+)\s*(?:%|percent)/gi;
  let match;
  while ((match = numericPattern.exec(text)) !== null) {
    const value = parseFloat(match[1]);
    if (!isNaN(value) && value >= 0 && value <= 100) {
      percentages.push({ value, raw: match[0] });
    }
  }

  // Pattern: ten percent (10%)
  const wordWithNumPattern =
    /(one|two|three|four|five|six|seven|eight|nine|ten|fifteen|twenty|twenty-five|thirty|forty|fifty)\s*(?:percent|\((\d+)%\))/gi;
  const wordToNumber: Record<string, number> = {
    one: 1,
    two: 2,
    three: 3,
    four: 4,
    five: 5,
    six: 6,
    seven: 7,
    eight: 8,
    nine: 9,
    ten: 10,
    fifteen: 15,
    twenty: 20,
    "twenty-five": 25,
    thirty: 30,
    forty: 40,
    fifty: 50,
  };

  while ((match = wordWithNumPattern.exec(text.toLowerCase())) !== null) {
    const value = match[2] ? parseFloat(match[2]) : wordToNumber[match[1]] || 0;
    if (value > 0 && !percentages.find((p) => p.value === value)) {
      percentages.push({ value, raw: match[0] });
    }
  }

  return percentages;
}

/**
 * Extract durations from text
 * Matches patterns like: 30 days, thirty (30) days, 2 years, 12 months
 */
export function extractDurations(text: string): Duration[] {
  const durations: Duration[] = [];
  const lowerText = text.toLowerCase();

  // Pattern: X (business) days/weeks/months/years
  const durationPattern =
    /(\d+)\s*(business\s+)?(days?|weeks?|months?|years?)/gi;
  let match;
  while ((match = durationPattern.exec(text)) !== null) {
    const value = parseInt(match[1], 10);
    const isBusiness = !!match[2];
    let unit: Duration["unit"] = "days";

    if (match[3].startsWith("week")) unit = "weeks";
    else if (match[3].startsWith("month")) unit = "months";
    else if (match[3].startsWith("year")) unit = "years";
    else if (isBusiness) unit = "business_days";

    durations.push({ value, unit, raw: match[0] });
  }

  // Pattern: written number + days (e.g., "thirty (30) days")
  const writtenPattern =
    /(one|two|three|four|five|six|seven|eight|nine|ten|fourteen|fifteen|twenty|thirty|forty|sixty|ninety)\s*(?:\(\d+\))?\s*(days?|weeks?|months?|years?)/gi;
  const writtenNumbers: Record<string, number> = {
    one: 1,
    two: 2,
    three: 3,
    four: 4,
    five: 5,
    six: 6,
    seven: 7,
    eight: 8,
    nine: 9,
    ten: 10,
    fourteen: 14,
    fifteen: 15,
    twenty: 20,
    thirty: 30,
    forty: 40,
    sixty: 60,
    ninety: 90,
  };

  while ((match = writtenPattern.exec(lowerText)) !== null) {
    const value = writtenNumbers[match[1]] || 0;
    if (value > 0) {
      let unit: Duration["unit"] = "days";
      if (match[2].startsWith("week")) unit = "weeks";
      else if (match[2].startsWith("month")) unit = "months";
      else if (match[2].startsWith("year")) unit = "years";

      if (!durations.find((d) => d.value === value && d.unit === unit)) {
        durations.push({ value, unit, raw: match[0] });
      }
    }
  }

  return durations;
}

// ========================================
// Clause-Specific Parameter Extractors
// ========================================

/**
 * Extract parameters specific to payment clauses
 */
export function extractPaymentParameters(
  text: string,
): Partial<PaymentParameters> {
  const params: Partial<PaymentParameters> = {};
  // const lowerText = text.toLowerCase(); // Reserved for future use

  // Pay-if-paid detection
  if (
    /pay\s+if\s+paid/i.test(text) ||
    /payment.*contingent.*upon.*receipt/i.test(text)
  ) {
    params.payIfPaid = true;
  }

  // Pay-when-paid detection
  if (/pay\s+when\s+paid/i.test(text) && !params.payIfPaid) {
    params.payWhenPaid = true;
  }

  // Retainage detection
  if (/retainage/i.test(text) || /retain.*percent/i.test(text)) {
    params.hasRetainage = true;
    const percentages = extractPercentages(text);
    // Look for retainage-specific percentage
    const retainageMatch = text.match(/retain(?:age)?.*?(\d+(?:\.\d+)?)\s*%/i);
    if (retainageMatch) {
      params.retainagePercentage = { value: parseFloat(retainageMatch[1]) };
    } else if (percentages.length > 0) {
      // Use first percentage found as likely retainage amount
      params.retainagePercentage = percentages[0];
    }
  }

  // Payment term days
  const termMatch = text.match(
    /(?:payment|pay).*?(?:within|after)\s*(\d+)\s*(?:calendar\s+)?days?/i,
  );
  if (termMatch) {
    params.paymentTermDays = parseInt(termMatch[1], 10);
  }

  // Progress payments
  if (/progress\s+payment/i.test(text)) {
    params.hasProgressPayments = true;
  }

  // Late payment interest
  const interestMatch = text.match(
    /(?:interest|penalty).*?(\d+(?:\.\d+)?)\s*%.*?(?:per\s+annum|annually|annual)/i,
  );
  if (interestMatch) {
    params.latePaymentInterestRate = { value: parseFloat(interestMatch[1]) };
  }

  return params;
}

/**
 * Extract parameters specific to liquidated damages clauses
 */
export function extractLiquidatedDamagesParameters(
  text: string,
): Partial<LiquidatedDamagesParameters> {
  const params: Partial<LiquidatedDamagesParameters> = {};
  // const lowerText = text.toLowerCase(); // Reserved for future use

  // Rate type detection
  if (/per\s+day|\$.*?\/\s*day|daily/i.test(text)) {
    params.rateType = "daily";
    // Extract daily rate
    const dailyMatch = text.match(
      /\$\s*([\d,]+(?:\.\d{2})?)\s*(?:per\s+day|\/\s*day|daily)/i,
    );
    if (dailyMatch) {
      params.dailyRate = {
        value: parseFloat(dailyMatch[1].replace(/,/g, "")),
        currency: "USD",
      };
    }
  } else if (/per\s+week|weekly/i.test(text)) {
    params.rateType = "weekly";
  }

  // Cap detection
  if (/(?:cap|maximum|not\s+(?:to\s+)?exceed|limit)/i.test(text)) {
    params.hasCap = true;

    // Cap as dollar amount
    const amounts = extractMonetaryAmounts(text);
    if (amounts.length > 0) {
      // If there's a daily rate, the cap is likely the larger amount
      const capCandidate = params.dailyRate
        ? amounts.find((a) => a.value > (params.dailyRate?.value || 0))
        : amounts[0];
      if (capCandidate) {
        params.capAmount = capCandidate;
      }
    }

    // Cap as percentage
    const capPercentMatch = text.match(
      /(?:cap|maximum|limit).*?(\d+(?:\.\d+)?)\s*%/i,
    );
    if (capPercentMatch) {
      params.capPercentage = { value: parseFloat(capPercentMatch[1]) };
    }

    // Cap in days
    const capDaysMatch = text.match(
      /(?:not\s+(?:to\s+)?exceed|maximum|cap).*?(\d+)\s*days?/i,
    );
    if (capDaysMatch) {
      params.capDays = parseInt(capDaysMatch[1], 10);
    }
  }

  // Force majeure exclusion
  if (
    /(?:exclud|except).*?force\s*majeure/i.test(text) ||
    /force\s*majeure.*?(?:excluded|excepted)/i.test(text)
  ) {
    params.excludesForceMajeure = true;
  }

  // Owner-caused delay exclusion
  if (
    /(?:exclud|except).*?(?:owner|contractor).*?(?:delay|cause)/i.test(text)
  ) {
    params.excludesOwnerCausedDelays = true;
  }

  // Bonus provision
  if (/bonus|incentive|early\s+completion/i.test(text)) {
    params.hasEarlyCompletionBonus = true;
  }

  return params;
}

/**
 * Extract parameters specific to insurance clauses
 */
export function extractInsuranceParameters(
  text: string,
): Partial<InsuranceParameters> {
  const params: Partial<InsuranceParameters> = {};
  // const amounts = extractMonetaryAmounts(text); // Reserved for future use
  // const lowerText = text.toLowerCase(); // Reserved for future use

  // General liability
  if (/general\s+liability|commercial\s+general\s+liability|cgl/i.test(text)) {
    params.glRequired = true;

    // Per occurrence
    const perOccMatch =
      text.match(/(?:per\s+occurrence|each\s+occurrence).*?\$\s*([\d,]+)/i) ||
      text.match(/\$\s*([\d,]+).*?(?:per\s+occurrence|each\s+occurrence)/i);
    if (perOccMatch) {
      params.glPerOccurrence = {
        value: parseFloat(perOccMatch[1].replace(/,/g, "")),
        currency: "USD",
      };
    }

    // Aggregate
    const aggregateMatch =
      text.match(/(?:general\s+)?aggregate.*?\$\s*([\d,]+)/i) ||
      text.match(/\$\s*([\d,]+).*?(?:general\s+)?aggregate/i);
    if (aggregateMatch) {
      params.glAggregate = {
        value: parseFloat(aggregateMatch[1].replace(/,/g, "")),
        currency: "USD",
      };
    }
  }

  // Workers compensation
  if (/workers?['\s]*comp/i.test(text)) {
    params.wcRequired = true;
    if (/statutory/i.test(text)) {
      params.wcStatutoryLimits = true;
    }
  }

  // Auto liability
  if (
    /auto(?:mobile)?\s+(?:liability|insurance)/i.test(text) ||
    /vehicle\s+liability/i.test(text)
  ) {
    params.autoRequired = true;
  }

  // Umbrella/excess
  if (/umbrella|excess\s+liability/i.test(text)) {
    params.umbrellaRequired = true;
    const umbrellaMatch =
      text.match(/umbrella.*?\$\s*([\d,]+)/i) ||
      text.match(/\$\s*([\d,]+).*?umbrella/i);
    if (umbrellaMatch) {
      params.umbrellaLimit = {
        value: parseFloat(umbrellaMatch[1].replace(/,/g, "")),
        currency: "USD",
      };
    }
  }

  // Additional insured
  if (/additional\s+insured/i.test(text)) {
    params.additionalInsuredRequired = true;
  }

  // Waiver of subrogation
  if (/waiver\s+of\s+subrogation/i.test(text)) {
    params.waiverOfSubrogation = true;
  }

  // Primary and non-contributory
  if (/primary.*?non-?contributory/i.test(text)) {
    params.primaryNonContributory = true;
  }

  return params;
}

/**
 * Extract parameters specific to termination clauses
 */
export function extractTerminationParameters(
  text: string,
): Partial<TerminationParameters> {
  const params: Partial<TerminationParameters> = {};
  // const durations = extractDurations(text); // Reserved for future use
  // const lowerText = text.toLowerCase(); // Reserved for future use

  // Termination for convenience
  if (
    /terminat.*?(?:for\s+)?convenience/i.test(text) ||
    /(?:for\s+)?convenience.*?terminat/i.test(text)
  ) {
    params.terminationForConvenience = true;
  }

  // Termination for cause
  if (
    /terminat.*?(?:for\s+)?(?:cause|default)/i.test(text) ||
    /(?:for\s+)?(?:cause|default).*?terminat/i.test(text)
  ) {
    params.terminationForCause = true;
  }

  // Notice periods
  const noticeMatch = text.match(
    /(\d+)\s*(?:days?|business\s+days?).*?(?:prior\s+)?(?:written\s+)?notice/i,
  );
  if (noticeMatch) {
    const days = parseInt(noticeMatch[1], 10);
    if (params.terminationForConvenience) {
      params.convenienceNoticePeriod = { value: days, unit: "days" };
    }
    if (params.terminationForCause) {
      params.causeNoticePeriod = { value: days, unit: "days" };
    }
  }

  // Cure period
  const cureMatch =
    text.match(
      /(?:cure|remedy|correct).*?(?:within\s+)?(\d+)\s*(?:days?|business\s+days?)/i,
    ) ||
    text.match(
      /(\d+)\s*(?:days?|business\s+days?).*?(?:to\s+)?(?:cure|remedy|correct)/i,
    );
  if (cureMatch) {
    params.curePeriod = { value: parseInt(cureMatch[1], 10), unit: "days" };
  }

  // Subcontractor can terminate
  if (
    /subcontractor.*?(?:may|shall\s+have\s+the\s+right\s+to).*?terminat/i.test(
      text,
    )
  ) {
    params.subcontractorCanTerminate = true;
  }

  return params;
}

/**
 * Extract parameters specific to warranty clauses
 */
export function extractWarrantyParameters(
  text: string,
): Partial<WarrantyParameters> {
  const params: Partial<WarrantyParameters> = {};
  // const durations = extractDurations(text); // Reserved for future use
  // const lowerText = text.toLowerCase(); // Reserved for future use

  // Warranty period
  const warrantyMatch =
    text.match(
      /warrant(?:y|ies).*?(?:for\s+)?(?:a\s+period\s+of\s+)?(\d+)\s*(months?|years?)/i,
    ) || text.match(/(\d+)\s*(months?|years?).*?warrant/i);
  if (warrantyMatch) {
    params.warrantyPeriod = {
      value: parseInt(warrantyMatch[1], 10),
      unit: warrantyMatch[2].startsWith("year") ? "years" : "months",
    };
  }

  // Warranty start trigger
  if (/substantial\s+completion/i.test(text)) {
    params.warrantyStartTrigger = "substantial_completion";
  } else if (/final\s+completion|final\s+acceptance/i.test(text)) {
    params.warrantyStartTrigger = "final_completion";
  }

  // Defect correction period
  const defectMatch = text.match(
    /(?:correct|repair|remedy).*?(?:defects?|deficienc).*?(?:within\s+)?(\d+)\s*days?/i,
  );
  if (defectMatch) {
    params.defectCorrectionPeriod = {
      value: parseInt(defectMatch[1], 10),
      unit: "days",
    };
  }

  return params;
}

/**
 * Extract parameters specific to schedule clauses
 */
export function extractScheduleParameters(
  text: string,
): Partial<ScheduleParameters> {
  const params: Partial<ScheduleParameters> = {};
  // const durations = extractDurations(text); // Reserved for future use
  // const lowerText = text.toLowerCase(); // Reserved for future use

  // Time is of the essence
  if (/time\s+is\s+of\s+the\s+essence/i.test(text)) {
    params.timeIsOfEssence = true;
  }

  // Contract duration
  const durationMatch = text.match(
    /(?:complete|completion|duration|perform).*?(?:within\s+)?(\d+)\s*(calendar\s+)?(days?|weeks?|months?)/i,
  );
  if (durationMatch) {
    params.contractDuration = {
      value: parseInt(durationMatch[1], 10),
      unit: durationMatch[3].startsWith("week")
        ? "weeks"
        : durationMatch[3].startsWith("month")
          ? "months"
          : "days",
    };
  }

  // Float ownership
  if (
    /float.*?(?:owned\s+by|belongs\s+to).*?(?:owner|contractor)/i.test(text)
  ) {
    if (/owner/i.test(text)) {
      params.floatOwnership = "owner";
    } else if (/contractor/i.test(text)) {
      params.floatOwnership = "contractor";
    }
  } else if (/project\s+float|shared\s+float/i.test(text)) {
    params.floatOwnership = "project";
  }

  // Milestones
  if (/milestone/i.test(text)) {
    params.hasMilestones = true;
  }

  // Delay notice
  if (
    /(?:notice|notify).*?delay/i.test(text) ||
    /delay.*?(?:notice|notify)/i.test(text)
  ) {
    params.delayNoticeRequired = true;
    const noticeMatch =
      text.match(/(\d+)\s*(?:days?|hours?).*?(?:notice|notify)/i) ||
      text.match(/(?:notice|notify).*?(?:within\s+)?(\d+)\s*(?:days?|hours?)/i);
    if (noticeMatch) {
      params.delayNoticePeriod = {
        value: parseInt(noticeMatch[1], 10),
        unit: "days",
      };
    }
  }

  return params;
}

/**
 * Extract parameters specific to indemnity clauses
 */
export function extractIndemnityParameters(
  text: string,
): Partial<IndemnityParameters> {
  const params: Partial<IndemnityParameters> = {};
  // const lowerText = text.toLowerCase(); // Reserved for future use

  // Indemnity scope
  if (
    /to\s+the\s+fullest\s+extent\s+permitted\s+by\s+law/i.test(text) ||
    /sole\s+negligence/i.test(text) ||
    /any\s+and\s+all\s+claims/i.test(text)
  ) {
    params.indemnityScope = "broad";
  } else if (
    /comparative\s+(?:fault|negligence)/i.test(text) ||
    /to\s+the\s+extent\s+caused\s+by/i.test(text)
  ) {
    params.indemnityScope = "intermediate";
  } else if (
    /solely\s+caused\s+by.*?(?:subcontractor|indemnitor)/i.test(text) ||
    /limited\s+(?:to|indemnity)/i.test(text)
  ) {
    params.indemnityScope = "limited";
  } else if (
    /mutual\s+indemnification/i.test(text) ||
    /each\s+party.*?indemnif/i.test(text)
  ) {
    params.indemnityScope = "mutual";
  }

  // Covers negligence
  if (
    /(?:including|even\s+if).*?(?:negligence|negligent)/i.test(text) ||
    /(?:caused\s+by|arising\s+from).*?(?:negligence|negligent\s+acts?)/i.test(
      text,
    )
  ) {
    params.coversNegligence = true;
  }

  // Covers sole negligence (very broad - often unenforceable)
  if (/sole\s+negligence/i.test(text) || /solely\s+negligent/i.test(text)) {
    params.coversSoleNegligence = true;
    params.coversNegligence = true;
  }

  // Cap on indemnity
  const amounts = extractMonetaryAmounts(text);
  if (
    /(?:limit|cap|maximum|not\s+exceed).*?(?:indemnity|liability)/i.test(text)
  ) {
    params.hasCap = true;
    if (amounts.length > 0) {
      params.capAmount = amounts[0];
    }
  }

  // Defense obligation
  if (/defend/i.test(text)) {
    params.requiresDefense = true;
  }

  // Force majeure exclusion
  if (/(?:exclud|except).*?force\s*majeure/i.test(text)) {
    params.excludesForceMajeure = true;
  }

  return params;
}

// ========================================
// Main Parameter Extraction Interface
// ========================================

export interface ExtractedParameters {
  amounts: MonetaryAmount[];
  percentages: Percentage[];
  durations: Duration[];
  clauseSpecific: Record<string, unknown>;
}

/**
 * Extract all parameters from clause text
 */
export function extractAllParameters(
  text: string,
  clauseType?: string,
): ExtractedParameters {
  const result: ExtractedParameters = {
    amounts: extractMonetaryAmounts(text),
    percentages: extractPercentages(text),
    durations: extractDurations(text),
    clauseSpecific: {},
  };

  // Extract clause-specific parameters
  switch (clauseType) {
    case "payment":
      result.clauseSpecific = extractPaymentParameters(text);
      break;
    case "liquidated_damages":
      result.clauseSpecific = extractLiquidatedDamagesParameters(text);
      break;
    case "insurance":
      result.clauseSpecific = extractInsuranceParameters(text);
      break;
    case "termination":
      result.clauseSpecific = extractTerminationParameters(text);
      break;
    case "warranty":
      result.clauseSpecific = extractWarrantyParameters(text);
      break;
    case "schedule":
      result.clauseSpecific = extractScheduleParameters(text);
      break;
    case "indemnity":
      result.clauseSpecific = extractIndemnityParameters(text);
      break;
  }

  return result;
}

// Export singleton-style functions for easy use
export const parameterExtractor = {
  extractMonetaryAmounts,
  extractPercentages,
  extractDurations,
  extractPaymentParameters,
  extractLiquidatedDamagesParameters,
  extractInsuranceParameters,
  extractTerminationParameters,
  extractWarrantyParameters,
  extractScheduleParameters,
  extractIndemnityParameters,
  extractAllParameters,
};
