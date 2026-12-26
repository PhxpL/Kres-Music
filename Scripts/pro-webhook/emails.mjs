// The email a buyer gets, the same as the one from Scripts/pro-delivery/Code.gs. Apps Script cannot import files,
// so the words are there twice; test.mjs fails when the two differ.

export const COPY = {
  en: {
    subject: 'Your KresMusic Pro key',
    thanks: 'Thank you for buying KresMusic Pro',
    yourKey: 'Your key:',
    step1: 'Open KresMusic on your Mac and go to Settings › KresMusic Pro.',
    step2: 'Paste the whole key into "Your key" and click Unlock.',
    keep: 'Keep this key for when you change your Mac.',
    help: 'Need help? Reply to this email.'
  },
  th: {
    subject: 'คีย์ KresMusic Pro ของคุณ',
    thanks: 'ขอบคุณที่ซื้อ KresMusic Pro',
    yourKey: 'คีย์ของคุณ:',
    step1: 'เปิด KresMusic บน Mac แล้วไปที่ การตั้งค่า › KresMusic Pro',
    step2: 'วางคีย์ทั้งบรรทัดในช่อง "Your key" แล้วกด Unlock',
    keep: 'เก็บคีย์นี้ไว้ใช้เมื่อเปลี่ยนเครื่อง',
    help: 'มีปัญหา ตอบกลับอีเมลนี้ได้เลย'
  },
  ja: {
    subject: 'KresMusic Pro のライセンスキー',
    thanks: 'KresMusic Pro をご購入いただきありがとうございます',
    yourKey: 'あなたのキー:',
    step1: 'Mac で KresMusic を開き、設定 › KresMusic Pro に移動します。',
    step2: 'キー全体を「Your key」に貼り付け、「Unlock」をクリックします。',
    keep: 'Mac を買い替えたときのために、このキーを保管してください。',
    help: 'お困りの場合は、このメールに返信してください。'
  },
  zh: {
    subject: '你的 KresMusic Pro 密钥',
    thanks: '感谢购买 KresMusic Pro',
    yourKey: '你的密钥：',
    step1: '在 Mac 上打开 KresMusic，前往 设置 › KresMusic Pro。',
    step2: '将完整密钥粘贴到“Your key”输入框，然后点击 Unlock。',
    keep: '请妥善保存此密钥，更换 Mac 时可继续使用。',
    help: '需要帮助？请直接回复此邮件。'
  },
  ko: {
    subject: 'KresMusic Pro 라이선스 키',
    thanks: 'KresMusic Pro를 구매해 주셔서 감사합니다',
    yourKey: '라이선스 키:',
    step1: 'Mac에서 KresMusic을 열고 설정 › KresMusic Pro로 이동하세요.',
    step2: '"Your key"에 전체 키를 붙여 넣고 Unlock을 클릭하세요.',
    keep: 'Mac을 바꿀 때 다시 사용할 수 있도록 이 키를 보관하세요.',
    help: '도움이 필요하시면 이 이메일에 회신해 주세요.'
  },
  de: {
    subject: 'Dein KresMusic Pro-Schlüssel',
    thanks: 'Vielen Dank für den Kauf von KresMusic Pro',
    yourKey: 'Dein Schlüssel:',
    step1: 'Öffne KresMusic auf deinem Mac und gehe zu Einstellungen › KresMusic Pro.',
    step2: 'Füge den gesamten Schlüssel in „Your key“ ein und klicke auf Unlock.',
    keep: 'Bewahre diesen Schlüssel für einen späteren Mac-Wechsel auf.',
    help: 'Brauchst du Hilfe? Antworte einfach auf diese E-Mail.'
  },
  fr: {
    subject: 'Votre clé KresMusic Pro',
    thanks: 'Merci pour votre achat de KresMusic Pro',
    yourKey: 'Votre clé :',
    step1: 'Ouvrez KresMusic sur votre Mac et allez dans Réglages › KresMusic Pro.',
    step2: 'Collez toute la clé dans « Your key » puis cliquez sur Unlock.',
    keep: 'Conservez cette clé pour votre prochain Mac.',
    help: 'Besoin d’aide ? Répondez simplement à cet e-mail.'
  },
  es: {
    subject: 'Tu clave de KresMusic Pro',
    thanks: 'Gracias por comprar KresMusic Pro',
    yourKey: 'Tu clave:',
    step1: 'Abre KresMusic en tu Mac y ve a Ajustes › KresMusic Pro.',
    step2: 'Pega la clave completa en "Your key" y haz clic en Unlock.',
    keep: 'Guarda esta clave para cuando cambies de Mac.',
    help: '¿Necesitas ayuda? Responde a este correo.'
  }
};

export function keyHTML(key, lang) {
  const c = COPY[lang] || COPY.en;
  return '<h1>' + c.thanks + '</h1><p>' + c.yourKey + '</p>' +
    '<p style="padding:14px;border-radius:10px;background:#f1f1f4;color:#111;font:14px ui-monospace,Menlo,monospace;' +
    'word-break:break-all;-webkit-user-select:all;user-select:all">' + key + '</p>' +
    '<ol><li>' + c.step1 + '</li><li>' + c.step2 + '</li></ol>' +
    '<p>' + c.keep + '</p>';
}

/** "Reply to this email" is written only when replies reach someone. */
export function keyMail(key, lang, { canReply = false } = {}) {
  const c = COPY[lang] || COPY.en;
  return {
    subject: c.subject,
    text: c.thanks + '\n\n' + c.yourKey + '\n\n' + key + '\n\n' +
      '1. ' + c.step1 + '\n2. ' + c.step2 + '\n\n' + c.keep + (canReply ? '\n\n' + c.help : ''),
    html: '<div style="max-width:520px;font:16px/1.6 -apple-system,sans-serif">' + keyHTML(key, lang) +
      (canReply ? '<p>' + c.help + '</p>' : '') + '</div>'
  };
}
