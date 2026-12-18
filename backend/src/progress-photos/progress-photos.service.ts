import { Injectable, NotFoundException, ServiceUnavailableException, UnsupportedMediaTypeException, HttpException, HttpStatus } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { type Model, Types } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { assertDay } from '../common/day.js';
import { MAX_IMAGE_BYTES, extensionFor } from '../storage/file-signature.js';
import { FileStorageService } from '../storage/file-storage.service.js';
import { type UploadedFileLike, validateUpload } from '../storage/upload-validation.js';
import { UsersService } from '../users/users.service.js';
import { ProgressPhoto } from './progress-photo.schema.js';

export const MAX_PHOTOS = 300;
/** Signed links last 10 minutes; the app asks again when it needs them. */
const LINK_SECONDS = 600;

@Injectable()
export class ProgressPhotosService {
  constructor(
    @InjectModel(ProgressPhoto.name) private readonly photos: Model<ProgressPhoto>,
    private readonly storage: FileStorageService,
    private readonly users: UsersService,
  ) {}

  async list(auth: AuthUser) {
    const user = await this.users.resolve(auth);
    const docs = await this.photos.find({ user: user._id }).sort({ date: -1, createdAt: -1 }).limit(MAX_PHOTOS).lean().exec();
    if (docs.length > 0) this.assertConfigured();
    return Promise.all(
      docs.map(async (d) => ({ id: d._id.toString(), date: d.date, url: await this.storage.signedUrl(d.file.path, LINK_SECONDS) })),
    );
  }

  async upload(auth: AuthUser, file: UploadedFileLike | undefined, date: unknown) {
    const day = assertDay(date);
    const mime = validateUpload(file, MAX_IMAGE_BYTES);
    if (mime === 'application/pdf') throw new UnsupportedMediaTypeException({ code: 'UNSUPPORTED_FILE' });
    this.assertConfigured();
    const user = await this.users.resolve(auth);
    if ((await this.photos.countDocuments({ user: user._id }).exec()) >= MAX_PHOTOS) {
      throw new HttpException({ code: 'PHOTO_LIMIT', limit: MAX_PHOTOS }, HttpStatus.TOO_MANY_REQUESTS);
    }
    const id = new Types.ObjectId();
    const path = `progress-photos/${user._id.toString()}/${id.toString()}.${extensionFor(mime)}`;
    await this.storage.upload(path, file!.buffer, mime);
    const doc = await this.photos.create({ _id: id, user: user._id, date: day, file: { path, mimeType: mime, size: file!.size } });
    return { id: doc._id.toString(), date: doc.date, url: await this.storage.signedUrl(path, LINK_SECONDS) };
  }

  async remove(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    if (!Types.ObjectId.isValid(id)) throw new NotFoundException({ code: 'PHOTO_NOT_FOUND' });
    const doc = await this.photos.findOneAndDelete({ _id: id, user: user._id }).exec();
    if (!doc) throw new NotFoundException({ code: 'PHOTO_NOT_FOUND' });
    await this.storage.remove(doc.file.path).catch(() => undefined);
  }

  private assertConfigured() {
    if (!this.storage.configured) throw new ServiceUnavailableException({ code: 'STORAGE_NOT_CONFIGURED' });
  }
}
