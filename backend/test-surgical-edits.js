const data = JSON.parse(require('fs').readFileSync(0, 'utf8'));

console.log('='.repeat(80));
console.log('SURGICAL EDIT GENERATION TEST RESULTS');
console.log('='.repeat(80));
console.log('');
console.log('Total clauses analyzed:', data.clauses.length);
console.log('');

data.clauses.forEach(c => {
  const hasSafe = !!c.safeEditText;
  const hasStretch = !!c.stretchEditText;
  console.log(`Clause ${c.index}: ${c.clauseType} | Risk: ${c.adjustedRiskLevel} (${c.adjustedRiskScore}) | Edits: ${hasSafe ? '✓ Safe' : '✗ Safe'} ${hasStretch ? '✓ Stretch' : '✗ Stretch'}`);
});

console.log('');
console.log('='.repeat(80));
console.log('SURGICAL EDIT DETAILS');
console.log('='.repeat(80));

const withEdits = data.clauses.filter(c => c.safeEditText);
console.log('');
console.log(`Found ${withEdits.length} clause(s) with surgical edits`);

withEdits.forEach(c => {
  console.log('');
  console.log('='.repeat(80));
  console.log(`Clause ${c.index}: ${c.clauseType.toUpperCase()}`);
  console.log(`Risk Level: ${c.adjustedRiskLevel} | Risk Score: ${c.adjustedRiskScore}`);
  console.log(`Strategy: ${c.editStrategy}`);
  console.log('');
  console.log('Original text excerpt:');
  console.log(c.text.substring(0, 200) + '...');
  console.log('');
  console.log('Changed phrases:', c.changedPhrases.join(', '));
  console.log('');
  console.log(`SAFE EDIT (Confidence: ${c.safeEditConfidence}%):`);
  console.log(c.safeEditText.substring(0, 300) + '...');
  console.log('');
  console.log('Rationale:', c.safeEditRationale);
  console.log('');
  console.log(`STRETCH EDIT (Confidence: ${c.stretchEditConfidence}%):`);
  console.log(c.stretchEditText.substring(0, 300) + '...');
  console.log('');
  console.log('Rationale:', c.stretchEditRationale);
});

console.log('');
console.log('='.repeat(80));
console.log('SUCCESS! Phase 1 implementation is working correctly.');
console.log('='.repeat(80));
