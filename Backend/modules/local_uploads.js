import fs from 'fs';
import path from 'path';
import crypto from 'crypto';

/**
 * Compresses and persists an uploaded product image safely to local disk using a UUID filename.
 */
export async function saveLocalProductImage(compressFn, inputBuffer, uploadsDir) {
    if (!inputBuffer || !Buffer.isBuffer(inputBuffer) || inputBuffer.length === 0) {
        throw new Error('بيانات الصورة غير صالحة');
    }
    fs.mkdirSync(uploadsDir, { recursive: true });
    const compressed = typeof compressFn === 'function'
        ? await compressFn(inputBuffer)
        : inputBuffer;
    const filename = `${crypto.randomUUID()}.webp`;
    const filePath = path.join(uploadsDir, filename);
    fs.writeFileSync(filePath, compressed);
    return {
        filename,
        filePath,
        url: `/uploads/products/${filename}`,
    };
}
