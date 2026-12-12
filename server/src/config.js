const path = require('path');

module.exports = {
  PORT: process.env.PORT !== undefined ? Number(process.env.PORT) : 3000,
  JWT_SECRET: process.env.JWT_SECRET || 'sup-secret-key-change-for-production-2026',
  ADMIN_USERNAME: process.env.ADMIN_USERNAME || '1',
  ADMIN_PASSWORD: process.env.ADMIN_PASSWORD || '123112233',
  DATA_DIR: path.join(__dirname, '..', 'data'),
  UPLOAD_DIR: path.join(__dirname, '..', 'uploads'),
  PUBLIC_DIR: path.join(__dirname, '..', 'public'),
  PROMPT_TEMPLATES: [
    {
      id: 'default',
      badge: '',
      prompt: 'أرسل لي رسائل دون الكشف عن هويتك!',
      promptEn: 'send me anonymous messages!',
      slug: '',
      gradient: ['#FF1E78', '#FF7B1C']
    },
    {
      id: 'confessions',
      badge: 'Confessions',
      prompt: 'أرسل لي اعترافات دون الكشف عن هويتك',
      promptEn: 'send me anonymous confessions!',
      slug: 'confessions',
      gradient: ['#2E38C6', '#8338EC']
    },
    {
      id: 'never',
      badge: 'NEVER HAVE I EVER',
      prompt: 'ارسل لي شيء لم تفعله أبداً، بسرية تامة',
      promptEn: 'send me a never have i ever, anonymously',
      slug: 'never',
      gradient: ['#5E17EB', '#9D4EDD']
    },
    {
      id: 'tbh',
      badge: 'tbh',
      prompt: 'لو استطعت تغيير أي شيء فيّ، فماذا سيكون؟',
      promptEn: 'if you could change one thing about me, what would it be?',
      slug: 'tbh',
      gradient: ['#FF2E93', '#4EA8DE']
    },
    {
      id: 'yourcrush',
      badge: 'YOUR CRUSH',
      prompt: 'احكي لي رأيك الصريح فيني بدون ما أعرفك',
      promptEn: 'tell me your honest opinion anonymously',
      slug: 'yourcrush',
      gradient: ['#FF477E', '#FF85A1']
    },
    {
      id: 'dealbreaker',
      badge: 'DEALBREAKER',
      prompt: 'ما الشيء الذي يجعلك تبتعد عن الشخص فوراً؟',
      promptEn: 'what is your biggest dealbreaker?',
      slug: 'dealbreaker',
      gradient: ['#1F2937', '#6B7280']
    }
  ],
  RANDOM_QUESTIONS: [
    'شنو أكثر شي يعجبك بشخصيتي؟ 👀',
    'لو نلتقي صدفة اليوم، شنو أول شي تقوله الي؟',
    'تتوقع أني شخص هادئ لو عصبي؟ 😂',
    'أكو سر ما گدر تتكلم بيه كدامي؟ احجي هنا محد يدري 🤫',
    'من ١ إلى ١٠، شگد تقيم ذوقي؟ ✨',
    'شنو أول انطباع أخذته عني من أول ما عرفتني؟',
    'أكو شي تتمنى أغيره بنفسي؟',
    'أجمل ذكرى عندك وياي شنو هي؟ 💭',
    'لو بيدك تكتبلي نصيحة اليوم، شنو تكتب؟',
    'غمازتك أو ضحكتك كلش حلوة بس حبيت أگلك 😌'
  ]
};
