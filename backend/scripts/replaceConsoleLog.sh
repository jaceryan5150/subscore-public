#!/bin/bash

# Replace console.log statements with structured logging
# This script updates all TypeScript files in src/

SRC_DIR="../src"

echo "=== Replacing console statements with structured logging ==="
echo ""

# Find all TypeScript files with console statements
FILES=$(cd "$SRC_DIR" && grep -rl "console\." --include="*.ts" .)

if [ -z "$FILES" ]; then
  echo "No console statements found"
  exit 0
fi

echo "Found files with console statements:"
echo "$FILES"
echo ""

# Process each file
cd "$SRC_DIR"

for FILE in $FILES; do
  echo "Processing: $FILE"

  # Check if file already has logger import
  if grep -q "from.*lib/logger" "$FILE" 2>/dev/null; then
    echo "  Already has logger import, skipping import addition"
  else
    # Add logger import after other imports
    # Find the last import line
    LAST_IMPORT_LINE=$(grep -n "^import" "$FILE" | tail -1 | cut -d: -f1)

    if [ -n "$LAST_IMPORT_LINE" ]; then
      # Insert after last import
      sed -i "${LAST_IMPORT_LINE}a import { logInfo, logError, logWarn, logDebug } from \"../../lib/logger\";" "$FILE"
      echo "  Added logger import"
    else
      # No imports, add at top
      sed -i "1i import { logInfo, logError, logWarn, logDebug } from \"../../lib/logger\";" "$FILE"
      echo "  Added logger import at top"
    fi
  fi

  # Replace console statements
  # console.log() -> logInfo()
  sed -i 's/console\.log(/logInfo(/g' "$FILE"

  # console.error() -> logError()
  sed -i 's/console\.error(/logError(/g' "$FILE"

  # console.warn() -> logWarn()
  sed -i 's/console\.warn(/logWarn(/g' "$FILE"

  # console.debug() -> logDebug()
  sed -i 's/console\.debug(/logDebug(/g' "$FILE"

  echo "  Replaced console statements"
  echo ""
done

echo "=== Replacement Complete ==="
echo ""
echo "⚠️  Note: Some logger imports may have incorrect paths"
echo "   Run the fix script to correct import paths"
