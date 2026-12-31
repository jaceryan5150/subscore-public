/**
 * Parsing Service
 * Extracts text and structure from PDF and DOCX files
 */

import { PdfReader } from "pdfreader";
import mammoth from "mammoth";

export interface ParsedDocument {
  rawText: string;
  pages: ParsedPage[];
  sections: ParsedSection[];
  metadata: {
    pageCount: number;
    characterCount: number;
  };
}

export interface ParsedPage {
  pageNumber: number;
  text: string;
}

export interface ParsedSection {
  heading: string;
  text: string;
  startIndex: number;
  endIndex: number;
}

export class ParsingService {
  /**
   * Parse a contract file (PDF or DOCX)
   */
  async parseFile(buffer: Buffer, mimeType: string): Promise<ParsedDocument> {
    if (mimeType === "application/pdf") {
      return this.parsePdf(buffer);
    } else if (
      mimeType === "application/vnd.openxmlformats-officedocument.wordprocessingml.document" ||
      mimeType === "application/msword"
    ) {
      return this.parseDocx(buffer);
    } else {
      throw new Error(`Unsupported file type: ${mimeType}`);
    }
  }

  /**
   * Parse PDF file using pdfreader
   */
  private async parsePdf(buffer: Buffer): Promise<ParsedDocument> {
    return new Promise((resolve, reject) => {
      const pdfReader = new PdfReader({});
      const pageTexts: Map<number, string> = new Map();
      let currentPage = 0;
      let currentY = 0;
      // eslint-disable-next-line @typescript-eslint/no-unused-vars
      const _textItems: Array<{ page: number; y: number; text: string }> = []; // Reserved for future structured extraction

      pdfReader.parseBuffer(buffer, (err, item) => {
        if (err) {
          const errorMessage = typeof err === 'string' ? err : (err as Error).message || String(err);
          reject(new Error(`Failed to parse PDF: ${errorMessage}`));
          return;
        }

        if (!item) {
          // End of file
          try {
            // Build pages array
            const pages: ParsedPage[] = [];
            const maxPage = Math.max(...Array.from(pageTexts.keys()));

            for (let i = 1; i <= maxPage; i++) {
              pages.push({
                pageNumber: i,
                text: pageTexts.get(i) || "",
              });
            }

            // Build raw text
            const rawText = pages.map((p) => p.text).join("\n\n");

            // Extract sections
            const sections = this.extractSections(rawText);

            resolve({
              rawText,
              pages,
              sections,
              metadata: {
                pageCount: maxPage,
                characterCount: rawText.length,
              },
            });
          } catch (error) {
            reject(error);
          }
          return;
        }

        if (item.page) {
          // New page
          currentPage = item.page;
          currentY = 0;
          if (!pageTexts.has(currentPage)) {
            pageTexts.set(currentPage, "");
          }
        }

        if (item.text) {
          // Text item
          const pageText = pageTexts.get(currentPage) || "";

          // Add newline if Y position changed significantly (new line)
          if (item.y && Math.abs(item.y - currentY) > 0.5) {
            pageTexts.set(currentPage, pageText + "\n" + item.text);
            currentY = item.y;
          } else {
            // Same line, add space
            pageTexts.set(currentPage, pageText + " " + item.text);
          }
        }
      });
    });
  }

  /**
   * Parse DOCX file
   */
  private async parseDocx(buffer: Buffer): Promise<ParsedDocument> {
    try {
      const result = await mammoth.extractRawText({ buffer });
      const rawText = result.value;

      // DOCX doesn't have pages in the same way, so we split by approximate length
      const pages: ParsedPage[] = this.splitIntoPages(rawText);

      // Extract sections
      const sections = this.extractSections(rawText);

      return {
        rawText,
        pages,
        sections,
        metadata: {
          pageCount: pages.length,
          characterCount: rawText.length,
        },
      };
    } catch (error) {
      throw new Error(`Failed to parse DOCX: ${error instanceof Error ? error.message : "Unknown error"}`);
    }
  }

  /**
   * Split text into approximate pages (for DOCX or when page info unavailable)
   */
  private splitIntoPages(text: string, charsPerPage: number = 3000): ParsedPage[] {
    const pages: ParsedPage[] = [];
    let currentPage = 1;
    let currentPos = 0;

    while (currentPos < text.length) {
      const pageText = text.substring(currentPos, currentPos + charsPerPage);
      pages.push({
        pageNumber: currentPage,
        text: pageText,
      });
      currentPos += charsPerPage;
      currentPage++;
    }

    return pages;
  }

  /**
   * Extract sections based on heading patterns
   * Looks for numbered sections, all-caps headings, etc.
   */
  private extractSections(text: string): ParsedSection[] {
    const sections: ParsedSection[] = [];
    const lines = text.split("\n");

    // Common heading patterns in construction contracts
    const headingPatterns = [
      /^(\d+\.?\s+[A-Z][A-Z\s]+)$/,           // "1. SCOPE OF WORK"
      /^([A-Z][A-Z\s]{10,})$/,                 // "PAYMENT TERMS"
      /^(ARTICLE\s+\d+[\s\S]*?)$/i,            // "Article 1 - General Provisions"
      /^(Section\s+\d+[\s\S]*?)$/i,            // "Section 1.1 - Definitions"
    ];

    let currentSection: { heading: string; text: string; startIndex: number } | null = null;
    let charIndex = 0;

    for (const line of lines) {
      const trimmedLine = line.trim();

      // Check if this line is a heading
      let isHeading = false;
      for (const pattern of headingPatterns) {
        if (pattern.test(trimmedLine) && trimmedLine.length < 100) {
          isHeading = true;
          break;
        }
      }

      if (isHeading) {
        // Save previous section
        if (currentSection) {
          sections.push({
            heading: currentSection.heading,
            text: currentSection.text.trim(),
            startIndex: currentSection.startIndex,
            endIndex: charIndex,
          });
        }

        // Start new section
        currentSection = {
          heading: trimmedLine,
          text: "",
          startIndex: charIndex,
        };
      } else if (currentSection) {
        // Add line to current section
        currentSection.text += line + "\n";
      }

      charIndex += line.length + 1; // +1 for newline
    }

    // Save final section
    if (currentSection) {
      sections.push({
        heading: currentSection.heading,
        text: currentSection.text.trim(),
        startIndex: currentSection.startIndex,
        endIndex: text.length,
      });
    }

    return sections;
  }

  /**
   * Split text into clause-like segments
   * For initial parsing, we split by paragraphs and filter out very short ones
   */
  splitIntoClauses(text: string): Array<{ text: string; index: number }> {
    const clauses: Array<{ text: string; index: number }> = [];

    // Split by double newlines (paragraph breaks)
    const paragraphs = text.split(/\n\s*\n/);

    let index = 0;
    for (const para of paragraphs) {
      const trimmed = para.trim();

      // Filter out very short paragraphs (likely not real clauses)
      if (trimmed.length > 50) {
        clauses.push({
          text: trimmed,
          index,
        });
        index++;
      }
    }

    return clauses;
  }
}

// Export singleton instance
export const parsingService = new ParsingService();
