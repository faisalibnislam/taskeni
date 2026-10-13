qrFor(text) {
  return import('qrcode').then((QR) => QR.toDataURL(text, { margin: 1, width: 176, color: { dark: '#1B1A14', light: '#FFFFFF' } })).catch(() => null);
}
