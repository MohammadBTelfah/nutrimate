import { Injectable } from '@nestjs/common';
import { DOCUMENT_MODEL, DocumentAiService, ExtractionError } from '../ai/document-ai.service.js';
import type { UploadMimeType } from '../storage/file-signature.js';
import { EXTRACTION_SYSTEM_PROMPT, type Extraction, ExtractionSchema } from './extraction.schema.js';

export { ExtractionError };
export const EXTRACTION_MODEL = DOCUMENT_MODEL;

/** Nutrition-plan transcription. The result is a draft for user review, never applied directly. */
@Injectable()
export class PlanExtractorService {
  constructor(private readonly ai: DocumentAiService) {}

  get configured() {
    return this.ai.configured;
  }

  async extract(file: Buffer, mimeType: UploadMimeType): Promise<Extraction> {
    const out = await this.ai.extract(file, mimeType, {
      system: EXTRACTION_SYSTEM_PROMPT,
      instruction: 'Transcribe this nutrition plan.',
      schema: ExtractionSchema,
    });
    if (!out.isNutritionPlan) throw new ExtractionError('NOT_A_PLAN');
    return out;
  }
}
