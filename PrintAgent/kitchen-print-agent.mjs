import fs from 'fs';
import net from 'net';
import path from 'path';
import { execFile } from 'child_process';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

export const ESC_POS_WIDTH_PX = 576; // 80mm thermal roll printable width (72 bytes)

export function parseHostPort(target, defaultPort = 9100) {
    const clean = String(target || '').trim();
    if (!clean) return { host: '', port: defaultPort };
    const idx = clean.lastIndexOf(':');
    if (idx > 0 && /^\d+$/.test(clean.slice(idx + 1))) {
        return {
            host: clean.slice(0, idx).trim(),
            port: Number(clean.slice(idx + 1)) || defaultPort,
        };
    }
    return { host: clean, port: defaultPort };
}

/**
 * Converts an uncompressed 24bpp or 32bpp Windows BMP buffer into
 * an ESC/POS GS v 0 raster command buffer with initialize + feed + partial cut.
 */
export function bmpBufferToEscPosRaster(bmpBuf) {
    if (!Buffer.isBuffer(bmpBuf) || bmpBuf.length < 54 || bmpBuf[0] !== 0x42 || bmpBuf[1] !== 0x4d) {
        throw new Error('Invalid BMP buffer');
    }
    const dataOffset = bmpBuf.readUInt32LE(10);
    const width = bmpBuf.readInt32LE(18);
    const rawHeight = bmpBuf.readInt32LE(22);
    const bpp = bmpBuf.readUInt16LE(28);
    const height = Math.abs(rawHeight);
    const bottomUp = rawHeight > 0;

    if (width <= 0 || height <= 0 || (bpp !== 24 && bpp !== 32)) {
        throw new Error(`Unsupported BMP dimensions/bpp: ${width}x${height} (${bpp}bpp)`);
    }

    const bytesPerPixel = bpp / 8;
    const bmpStride = Math.floor((width * bpp + 31) / 32) * 4;
    const widthBytes = Math.ceil(width / 8);
    const rasterData = Buffer.alloc(widthBytes * height, 0);

    for (let y = 0; y < height; y++) {
        const srcY = bottomUp ? (height - 1 - y) : y;
        const rowOffset = dataOffset + srcY * bmpStride;
        const dstRowOffset = y * widthBytes;

        for (let x = 0; x < width; x++) {
            const pxOffset = rowOffset + x * bytesPerPixel;
            if (pxOffset + 2 >= bmpBuf.length) continue;
            const b = bmpBuf[pxOffset];
            const g = bmpBuf[pxOffset + 1];
            const r = bmpBuf[pxOffset + 2];
            const luminance = (r * 299 + g * 587 + b * 114) / 1000;
            if (luminance < 175) {
                rasterData[dstRowOffset + (x >> 3)] |= (0x80 >> (x & 7));
            }
        }
    }

    const header = Buffer.from([
        0x1b, 0x40, // ESC @ (Init)
        0x1d, 0x76, 0x30, 0x00, // GS v 0 m=0
        widthBytes & 0xff, (widthBytes >> 8) & 0xff,
        height & 0xff, (height >> 8) & 0xff,
    ]);
    const footer = Buffer.from([
        0x1b, 0x64, 0x04, // ESC d 4 (Feed 4 lines)
        0x1d, 0x56, 0x42, 0x00, // GS V 66 0 (Partial cut)
    ]);

    return Buffer.concat([header, rasterData, footer]);
}

function sendTcpBuffer(host, port, buffer, timeoutMs = 8000) {
    return new Promise((resolve, reject) => {
        const socket = new net.Socket();
        let settled = false;
        const done = (err) => {
            if (settled) return;
            settled = true;
            socket.destroy();
            if (err) reject(err);
            else resolve();
        };

        socket.setTimeout(timeoutMs);
        socket.on('timeout', () => done(new Error(`انتهت مهلة الاتصال بالطابعة ${host}:${port}`)));
        socket.on('error', (err) => done(new Error(`فشل الاتصال بالطابعة ${host}:${port} (${err.message})`)));
        socket.connect(port, host, () => {
            socket.write(buffer, (writeErr) => {
                if (writeErr) return done(writeErr);
                socket.end(() => done(null));
            });
        });
    });
}

function runPowerShell(scriptText, envVars = {}) {
    return new Promise((resolve, reject) => {
        const encoded = Buffer.from(scriptText, 'utf16le').toString('base64');
        execFile(
            'powershell.exe',
            ['-NoProfile', '-NonInteractive', '-EncodedCommand', encoded],
            {
                env: { ...process.env, ...envVars },
                maxBuffer: 25 * 1024 * 1024,
                timeout: 30000,
                windowsHide: true,
            },
            (err, stdout, stderr) => {
                if (err) {
                    const detail = (stderr || err.message || '').trim();
                    reject(new Error(detail || 'PowerShell execution failed'));
                } else {
                    resolve(stdout);
                }
            }
        );
    });
}

const WIN_TICKET_DRAW_PS = `
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
$rawJson = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($env:ASCS_TICKET_B64))
$ticket = $rawJson | ConvertFrom-Json

function Draw-TicketPage($g, [int]$pageWidth) {
  $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
  $g.Clear([System.Drawing.Color]::White)
  $pad = 12
  $w = $pageWidth - ($pad * 2)
  $brush = [System.Drawing.Brushes]::Black
  $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::Black, 2)
  $pen.DashStyle = [System.Drawing.Drawing2D.DashStyle]::Dash

  $rtl = New-Object System.Drawing.StringFormat
  $rtl.Alignment = [System.Drawing.StringAlignment]::Near
  $rtl.FormatFlags = [System.Drawing.StringFormatFlags]::DirectionRightToLeft

  $centerFmt = New-Object System.Drawing.StringFormat
  $centerFmt.Alignment = [System.Drawing.StringAlignment]::Center
  $centerFmt.FormatFlags = [System.Drawing.StringFormatFlags]::DirectionRightToLeft

  $fTitle = New-Object System.Drawing.Font("Tahoma", 15, [System.Drawing.FontStyle]::Bold)
  $fSub   = New-Object System.Drawing.Font("Tahoma", 10, [System.Drawing.FontStyle]::Regular)
  $fHead  = New-Object System.Drawing.Font("Tahoma", 12, [System.Drawing.FontStyle]::Bold)
  $fMeta  = New-Object System.Drawing.Font("Tahoma", 10, [System.Drawing.FontStyle]::Bold)
  $fItem  = New-Object System.Drawing.Font("Tahoma", 12, [System.Drawing.FontStyle]::Bold)
  $fNote  = New-Object System.Drawing.Font("Tahoma", 10, [System.Drawing.FontStyle]::Regular)

  $y = 10

  function Add-Line([string]$txt, $font, $fmt, [int]$gap = 4) {
    if ([string]::IsNullOrWhiteSpace($txt)) { return }
    $rect = New-Object System.Drawing.RectangleF($pad, $y, $w, 2000)
    $sz = $g.MeasureString($txt, $font, $w, $fmt)
    $drawRect = New-Object System.Drawing.RectangleF($pad, $y, $w, [Math]::Ceiling($sz.Height) + 2)
    $g.DrawString($txt, $font, $brush, $drawRect, $fmt)
    $script:y += [int][Math]::Ceiling($sz.Height) + $gap
  }

  Add-Line "تذكرة المطبخ / البار" $fTitle $centerFmt 4
  if ($ticket.cafeName) { Add-Line ([string]$ticket.cafeName) $fSub $centerFmt 6 }
  $g.DrawLine($pen, $pad, $y, $pageWidth - $pad, $y)
  $y += 8

  $orderTitle = "طلب #" + [string]$ticket.orderNumber + "  |  " + [string]$ticket.table
  Add-Line $orderTitle $fHead $rtl 4
  if ($ticket.time) { Add-Line ("الوقت: " + [string]$ticket.time) $fNote $rtl 3 }
  if ($ticket.customerName) { Add-Line ("العميل: " + [string]$ticket.customerName) $fNote $rtl 3 }
  if ($ticket.baristaName) { Add-Line ("الباريستا: " + [string]$ticket.baristaName) $fMeta $rtl 3 }
  if ($ticket.paymentType) { Add-Line ("الدفع: " + [string]$ticket.paymentType) $fNote $rtl 4 }

  $g.DrawLine($pen, $pad, $y, $pageWidth - $pad, $y)
  $y += 10

  foreach ($it in $ticket.items) {
    $line = ([string]$it.qty) + "x   " + ([string]$it.name)
    Add-Line $line $fItem $rtl 3
    if ($it.note -and -not [string]::IsNullOrWhiteSpace([string]$it.note)) {
      Add-Line ("   ملاحظة: " + ([string]$it.note).Trim()) $fNote $rtl 4
    }
  }

  if ($ticket.orderNote -and -not [string]::IsNullOrWhiteSpace([string]$ticket.orderNote)) {
    $y += 4
    Add-Line ("ملاحظة عامة: " + [string]$ticket.orderNote) $fMeta $rtl 4
  }

  $y += 6
  $g.DrawLine($pen, $pad, $y, $pageWidth - $pad, $y)
  $y += 18
  return $y
}
`;

async function renderWindowsBmpBase64(ticketPayload) {
    const script = `
${WIN_TICKET_DRAW_PS}
$dummyBmp = New-Object System.Drawing.Bitmap(${ESC_POS_WIDTH_PX}, 200)
$dummyG = [System.Drawing.Graphics]::FromImage($dummyBmp)
$neededH = Draw-TicketPage $dummyG ${ESC_POS_WIDTH_PX}
$dummyG.Dispose()
$dummyBmp.Dispose()

$finalH = [Math]::Max(180, $neededH)
$bmp = New-Object System.Drawing.Bitmap(${ESC_POS_WIDTH_PX}, $finalH, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Draw-TicketPage $g ${ESC_POS_WIDTH_PX} | Out-Null
$g.Dispose()

$ms = New-Object System.IO.MemoryStream
$bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Bmp)
$bmp.Dispose()
[Convert]::ToBase64String($ms.ToArray())
`;
    const b64 = await runPowerShell(script, {
        ASCS_TICKET_B64: Buffer.from(JSON.stringify(ticketPayload), 'utf8').toString('base64'),
    });
    return b64.trim();
}

async function printViaWindowsSpooler(ticketPayload, printerName) {
    const script = `
${WIN_TICKET_DRAW_PS}
$targetName = $env:ASCS_PRINTER_NAME
$pd = New-Object System.Drawing.Printing.PrintDocument
$pd.PrintController = New-Object System.Drawing.Printing.StandardPrintController
if (-not [string]::IsNullOrWhiteSpace($targetName)) {
  $pd.PrinterSettings.PrinterName = $targetName
  if (-not $pd.PrinterSettings.IsValid) {
    throw ("الطابعة غير موجودة في ويندوز: " + $targetName)
  }
}
$pd.DefaultPageSettings.Margins = New-Object System.Drawing.Printing.Margins(0, 0, 0, 0)
$pd.add_PrintPage({
  param($sender, $e)
  $w = [Math]::Min(300, $e.PageBounds.Width)
  Draw-TicketPage $e.Graphics ([int]$w) | Out-Null
  $e.HasMorePages = $false
})
$pd.Print()
`;
    await runPowerShell(script, {
        ASCS_TICKET_B64: Buffer.from(JSON.stringify(ticketPayload), 'utf8').toString('base64'),
        ASCS_PRINTER_NAME: String(printerName || '').trim(),
    });
}

async function printJob(ticketPayload, printerType, printerTarget) {
    if (printerType === 'windows') {
        if (process.platform !== 'win32') {
            throw new Error('طباعة ويندوز المباشرة تعمل فقط على نظام Windows');
        }
        await printViaWindowsSpooler(ticketPayload, printerTarget);
        return;
    }

    // Network LAN / WiFi ESC-POS (Port 9100)
    const { host, port } = parseHostPort(printerTarget, 9100);
    if (!host) {
        throw new Error('لم يتم تحديد IP طابعة المطبخ في إعدادات الأدمن');
    }

    if (process.platform === 'win32') {
        const b64 = await renderWindowsBmpBase64(ticketPayload);
        const bmpBuf = Buffer.from(b64, 'base64');
        const escPosBuf = bmpBufferToEscPosRaster(bmpBuf);
        await sendTcpBuffer(host, port, escPosBuf);
    } else {
        // Fallback plain ESC/POS text on non-Windows hosts
        const lines = [
            '\x1b@',
            `ORDER #${ticketPayload.orderNumber} - ${ticketPayload.table}`,
            `TIME: ${ticketPayload.time}`,
            '--------------------------------',
            ...(ticketPayload.items || []).map((i) => `${i.qty}x ${i.name}${i.note ? ` (${i.note})` : ''}`),
            '--------------------------------\n\n\n\x1dV\x42\x00',
        ].join('\n');
        await sendTcpBuffer(host, port, Buffer.from(lines, 'utf8'));
    }
}

async function listWindowsPrinters() {
    if (process.platform !== 'win32') return [];
    try {
        const out = await runPowerShell('Get-Printer | Select-Object -ExpandProperty Name');
        return out.split(/\r?\n/).map((s) => s.trim()).filter(Boolean);
    } catch {
        return [];
    }
}

function loadConfig() {
    const configPath = path.join(__dirname, 'print-agent.config.json');
    let fileCfg = {};
    if (fs.existsSync(configPath)) {
        try {
            fileCfg = JSON.parse(fs.readFileSync(configPath, 'utf8'));
        } catch (err) {
            console.error('Failed parsing print-agent.config.json:', err.message);
        }
    }
    return {
        serverUrl: (process.env.SERVER_URL || fileCfg.serverUrl || 'http://localhost:3000').replace(/\/+$/, ''),
        printKey: (process.env.PRINT_KEY || fileCfg.printKey || '').trim(),
        pollIntervalMs: Math.max(1000, Number(process.env.POLL_MS || fileCfg.pollIntervalMs) || 2000),
        overridePrinterType: (process.env.PRINTER_TYPE || fileCfg.overridePrinterType || '').trim(),
        overridePrinterTarget: (process.env.PRINTER_TARGET || fileCfg.overridePrinterTarget || '').trim(),
    };
}

async function startAgent() {
    const cfg = loadConfig();
    if (!cfg.printKey) {
        console.error('❌ PRINT_KEY غير موجود! ضع printKey في print-agent.config.json أو متغير PRINT_KEY.');
        process.exit(1);
    }

    console.log('====================================================');
    console.log('   ASCS Cafe — Kitchen Direct Print Agent Started   ');
    console.log('====================================================');
    console.log(`Server : ${cfg.serverUrl}`);
    console.log(`Key    : ${cfg.printKey.slice(0, 6)}...`);
    if (process.platform === 'win32') {
        const printers = await listWindowsPrinters();
        if (printers.length > 0) {
            console.log('Installed Windows Printers:');
            printers.forEach((p) => console.log(`  • ${p}`));
        }
    }
    console.log('Listening for kitchen print jobs...\n');

    let busy = false;
    const poll = async () => {
        if (busy) return;
        busy = true;
        try {
            const resp = await fetch(`${cfg.serverUrl}/api/print-agent/jobs`, {
                headers: { 'x-print-key': cfg.printKey },
            });
            if (!resp.ok) {
                const text = await resp.text();
                console.error(`[${new Date().toLocaleTimeString()}] Server error ${resp.status}: ${text}`);
                return;
            }
            const data = await resp.json();
            const jobs = Array.isArray(data.jobs) ? data.jobs : [];
            const pType = cfg.overridePrinterType || data.printerType || 'network';
            const pTarget = cfg.overridePrinterTarget || data.printerTarget || '';

            for (const job of jobs) {
                console.log(`[${new Date().toLocaleTimeString()}] Printing Job #${job.id} (Order #${job.payload?.orderNumber}) -> [${pType}] ${pTarget || '(Default Windows Printer)'}`);
                let ackOk = true;
                let ackErr = '';
                try {
                    await printJob(job.payload, pType, pTarget);
                    console.log(`   ✅ Printed Job #${job.id}`);
                } catch (printErr) {
                    ackOk = false;
                    ackErr = printErr.message || String(printErr);
                    console.error(`   ❌ Failed Job #${job.id}: ${ackErr}`);
                }

                await fetch(`${cfg.serverUrl}/api/print-agent/jobs/${job.id}/ack`, {
                    method: 'POST',
                    headers: {
                        'Content-Type': 'application/json',
                        'x-print-key': cfg.printKey,
                    },
                    body: JSON.stringify({ success: ackOk, error: ackErr }),
                }).catch((e) => console.error('Ack failed:', e.message));
            }
        } catch (err) {
            console.error(`[${new Date().toLocaleTimeString()}] Connection error:`, err.message);
        } finally {
            busy = false;
        }
    };

    await poll();
    setInterval(poll, cfg.pollIntervalMs);
}

// Run only when invoked directly (not when imported by unit tests)
const invokedPath = process.argv[1] ? path.resolve(process.argv[1]) : '';
if (invokedPath && invokedPath === path.resolve(__filename)) {
    startAgent();
}
