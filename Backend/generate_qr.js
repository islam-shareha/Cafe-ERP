import QRCode from 'qrcode';
import fs from 'fs';
import path from 'path';
import os from 'os';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

// الحصول على عنوان IP المحلي للجهاز تلقائياً
function getLocalIp() {
    const interfaces = os.networkInterfaces();
    for (const name of Object.keys(interfaces)) {
        for (const iface of interfaces[name]) {
            if (iface.family === 'IPv4' && !iface.internal) {
                return iface.address;
            }
        }
    }
    return '192.168.1.2';
}

const localIp = getLocalIp();
const port = process.env.PORT || 3000;
const menuUrl = `http://${localIp}:${port}/menu`;
const reviewsUrl = `http://${localIp}:${port}/reviews`;

console.log(`📡 Local Menu URL:    ${menuUrl}`);
console.log(`⭐ Local Reviews URL: ${reviewsUrl}`);

const menuPngOptions = {
    errorCorrectionLevel: 'H',
    type: 'image/png',
    quality: 0.95,
    margin: 2,
    width: 1000,
    color: {
        dark: '#064E3B',
        light: '#FFFFFF'
    }
};

const menuSvgOptions = {
    errorCorrectionLevel: 'H',
    type: 'svg',
    margin: 2,
    width: 1000,
    color: {
        dark: '#064E3B',
        light: '#FFFFFF'
    }
};

const reviewsPngOptions = {
    errorCorrectionLevel: 'H',
    type: 'image/png',
    quality: 0.95,
    margin: 2,
    width: 1000,
    color: {
        dark: '#1E120B',
        light: '#FFFFFF'
    }
};

const reviewsSvgOptions = {
    errorCorrectionLevel: 'H',
    type: 'svg',
    margin: 2,
    width: 1000,
    color: {
        dark: '#1E120B',
        light: '#FFFFFF'
    }
};

async function generate() {
    const publicDir = process.env.FRONTEND_DIR
        ? path.resolve(process.env.FRONTEND_DIR, 'public')
        : path.resolve(__dirname, '..', 'Frontend', 'public');
    fs.mkdirSync(publicDir, { recursive: true });

    // 1. توليد كيو آر المنيو الإلكتروني (منفصل)
    const publicMenuPng = path.join(publicDir, 'qr_code_menu.png');
    await QRCode.toFile(publicMenuPng, menuUrl, menuPngOptions);
    console.log(`✅ Menu QR PNG saved to: ${publicMenuPng}`);

    const publicMenuSvg = path.join(publicDir, 'qr_code_menu.svg');
    const menuSvgString = await QRCode.toString(menuUrl, menuSvgOptions);
    fs.writeFileSync(publicMenuSvg, menuSvgString, 'utf8');
    console.log(`✅ Menu QR SVG saved to: ${publicMenuSvg}`);

    const rootMenuPng = path.join(__dirname, '..', 'كيو_آر_المنيو.png');
    await QRCode.toFile(rootMenuPng, menuUrl, menuPngOptions);
    console.log(`🎉 Print-ready Menu QR saved to: ${rootMenuPng}`);

    // 2. توليد كيو آر تقييمات العملاء (منفصل تماماً)
    const publicReviewsPng = path.join(publicDir, 'qr_code_reviews.png');
    await QRCode.toFile(publicReviewsPng, reviewsUrl, reviewsPngOptions);
    console.log(`✅ Reviews QR PNG saved to: ${publicReviewsPng}`);

    const publicReviewsSvg = path.join(publicDir, 'qr_code_reviews.svg');
    const reviewsSvgString = await QRCode.toString(reviewsUrl, reviewsSvgOptions);
    fs.writeFileSync(publicReviewsSvg, reviewsSvgString, 'utf8');
    console.log(`✅ Reviews QR SVG saved to: ${publicReviewsSvg}`);

    const rootReviewsPng = path.join(__dirname, '..', 'كيو_آر_تقييمات_العملاء.png');
    await QRCode.toFile(rootReviewsPng, reviewsUrl, reviewsPngOptions);
    console.log(`🎉 Print-ready Reviews QR saved to: ${rootReviewsPng}`);

    const legacyCombined = path.join(__dirname, '..', 'كيو_آر_المنيو_والتقييمات.png');
    if (fs.existsSync(legacyCombined)) {
        fs.unlinkSync(legacyCombined);
    }
}

generate().catch(err => {
    console.error('❌ Error generating QR code:', err);
});
