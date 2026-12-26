import type { Lang } from './content';

/** Shown publicly; the address people write to about their data. */
export const contactEmail = 'telfahmohammad2003@gmail.com';

/** A section's text is a list of paragraphs; a nested list becomes bullets. */
type Section = { id: string; title: string; body: (string | string[])[] };
export type Privacy = { title: string; description: string; updated: string; intro: string[]; sections: Section[]; contact: string; home: string };

const ar: Privacy = {
  title: 'سياسة الخصوصية',
  description: 'شو البيانات اللي بيحفظها نيوتري ميت، ليش، مين بيوصلها، وكيف تحذفها.',
  updated: 'آخر تحديث: 26 كانون الأول 2026',
  intro: [
    'هاي السياسة لتطبيق نيوتري ميت وموقعه. المسؤول عنهم وعن بياناتك هو محمد طلفاح (Mohammad Telfah).',
    'باختصار: بنحفظ اللي بتدخله عشان التطبيق يشتغل. ما بنبيع بياناتك، وما في إعلانات ولا أدوات تتبّع. وبتقدر تحذف كل إشي من التطبيق بأي وقت.',
  ],
  sections: [
    {
      id: 'data',
      title: 'شو بنحفظ',
      body: [
        'بنحفظ بس اللي إنت بتدخله أو بترفعه، ومنه بيانات صحية:',
        [
          'الحساب: إيميلك وكلمة المرور. كلمة المرور بتنحفظ مشفّرة عند خدمة تسجيل الدخول، وما بنقدر نشوفها.',
          'ملفك الصحي: الاسم، تاريخ الميلاد، الجنس، الطول، الوزن والوزن المستهدف، النشاط، الهدف، تفضيلات الأكل، الحساسية، الحالات الصحية، ومواعيد النوم.',
          'الخطط الغذائية وتقارير الجسم اللي بترفعها، والملفات الأصلية تبعتها.',
          'صور التقدّم اللي بتضيفها.',
          'سجلاتك: الوجبات والميّ والصيام والقياسات.',
          'عدد مرات استخدامك للذكاء الاصطناعي كل يوم، عشان الحد اليومي.',
        ],
        'على تلفونك بتنحفظ نسخة من بياناتك الأخيرة عشان التطبيق يشتغل بلا إنترنت، ومواعيد التذكير وقائمة التسوّق.',
        'السيرفرات بتسجّل معلومات تقنية زي عنوان الإنترنت (IP) ووقت الطلب، للحماية وحل المشاكل.',
      ],
    },
    {
      id: 'use',
      title: 'ليش بنستخدمها',
      body: [
        'عشان نعرض خطتك ونحسب أهدافك ونتابع تقدّمك ونذكّرك، ونحمي الخدمة. ما بنستخدمها لأي إشي ثاني.',
        'لما تدخل بيانات صحية أو ترفع ملف، إنت بتوافق نستخدمها لهالغرض. بتقدر تسحب موافقتك بحذف البيانات أو الحساب.',
      ],
    },
    {
      id: 'ai',
      title: 'الذكاء الاصطناعي',
      body: [
        'ميزات الذكاء الاصطناعي بتشتغل عن طريق شركة Anthropic. لما تستخدم ميزة منها، بينبعت لها اللي بتحتاجه بس:',
        [
          'رفع خطة أو تقرير جسم: الملف كامل. إذا اسمك مكتوب عليه، بيوصل معه.',
          'تصوير وجبة: الصورة. إحنا ما بنحفظها.',
          'المساعد: رسائلك، ومعها هدفك وتفضيلاتك وحساسيتك وحالاتك الصحية وآخر وزن، وخطتك ووجباتك وميّتك لليوم.',
          'جدول الأسبوع: هدفك وجنسك وتفضيلاتك وحساسيتك وحالاتك الصحية، وآخر خطة وأسماء أكلاتها.',
          'تبديل الأكلات وتقدير السعرات وشرح التقرير وملخص الأسبوع: الأكلات أو القياسات أو الأرقام المطلوبة، ومع التبديل حساسيتك.',
        ],
        'ما بنبعت اسمك ولا إيميلك من حسابك. وحسب سياسة Anthropic، البيانات ما بتُستخدم لتدريب نماذجها، وبتنحذف عادةً خلال 30 يوم. ممكن تنحفظ مدة أطول إذا خالف المحتوى شروط الاستخدام أو طلب القانون.',
        'المحادثة مع المساعد ما بتنحفظ عنا.',
        'إذا ما بدك تستخدم الذكاء الاصطناعي، بتقدر تدخل خطتك وقياساتك وتسجّل وجباتك بإيدك.',
      ],
    },
    {
      id: 'sharing',
      title: 'مين بيوصل للبيانات',
      body: [
        'ما بنبيع بياناتك ولا بنشاركها مع معلنين. بتمرّ بس على الشركات اللي بتشغّل الخدمة:',
        [
          'Supabase: تسجيل الدخول وحفظ الملفات والصور.',
          'MongoDB Atlas: قاعدة البيانات.',
          'Render: السيرفر.',
          'Anthropic: ميزات الذكاء الاصطناعي.',
          'Vercel: هذا الموقع، وGitHub: ملف التنزيل. الموقع ما فيه كوكيز تتبّع.',
          'Google Fonts: التلفون بينزّل منه خط عند عمل ملف PDF، بدون بياناتك الصحية.',
        ],
        'سيرفرات هالشركات ممكن تكون برّا بلدك. وممكن نعطي بيانات إذا ألزمنا القانون.',
        'التقرير أو الملف اللي إنت بتشاركه من التطبيق بيروح لمين ما اخترت.',
      ],
    },
    {
      id: 'security',
      title: 'كيف بنحميها',
      body: ['الاتصال مشفّر. ملفاتك وصورك خاصة، وبتنفتح بس بروابط مؤقتة من حسابك. وكل حساب ما بيشوف إلا بياناته. ومع هيك، ما في خدمة آمنة 100%.'],
    },
    {
      id: 'delete',
      title: 'حذف الحساب والبيانات',
      body: [
        'من التطبيق: افتح القائمة، اختر "حذف الحساب"، واكتب كلمة المرور.',
        'إذا ما قدرت تفتح التطبيق، ابعتلنا من نفس إيميل حسابك واطلب حذفه، وبنحذفه خلال 30 يوم.',
        'بينحذف فوراً ونهائياً: الحساب، ملفك الصحي، الخطط، التقارير، الصور، وكل السجلات.',
        'بيضل رقم عشوائي بدون اسم أو إيميل لمدة يوم تقريباً عشان ما يرجع الحساب بالغلط. وممكن تضل آثار تقنية بسجلات الشركات المشغّلة أو نسخها الاحتياطية لمدة محدودة.',
        'بتقدر كمان تحذف خطة أو تقرير أو صورة أو سجل لحاله من التطبيق. وطول ما حسابك موجود، بنحتفظ ببياناته.',
      ],
    },
    {
      id: 'rights',
      title: 'حقوقك',
      body: ['بتقدر تشوف بياناتك وتعدّلها من التطبيق، وتطلب نسخة منها أو تسأل عنها أو تعترض على استخدامها بإيميل. وممكن يعطيك قانون بلدك حقوق إضافية.'],
    },
    { id: 'age', title: 'العمر', body: ['التطبيق لعمر 16 سنة وفوق. إذا عرفنا إن حساب لحدا أصغر، بنحذفه.'] },
    {
      id: 'changes',
      title: 'تغيير السياسة',
      body: ['إذا غيّرنا السياسة، بنحدّث هالصفحة وتاريخها. وإذا كان التغيير مهم، بننبّهك قبل ما يبدأ.'],
    },
  ],
  contact: 'للتواصل بخصوص بياناتك:',
  home: 'ارجع للرئيسية',
};

const en: Privacy = {
  title: 'Privacy policy',
  description: 'What NutriMate stores, why, who can reach it, and how to delete it.',
  updated: 'Last updated: 26 December 2026',
  intro: [
    'This policy covers the NutriMate app and website. Mohammad Telfah is responsible for both and for your data.',
    "In short: we store what you enter so the app can work. We don't sell your data, and there are no ads or tracking tools. You can delete everything from the app at any time.",
  ],
  sections: [
    {
      id: 'data',
      title: 'What we store',
      body: [
        'Only what you enter or upload, which includes health data:',
        [
          "Account: your email and password. The sign-in service stores the password in scrambled form and we can't see it.",
          'Health profile: name, date of birth, gender, height, weight and target weight, activity, goal, food preferences, allergies, health conditions and sleep times.',
          'The meal plans and body reports you upload, with their original files.',
          'The progress photos you add.',
          'Your records: meals, water, fasting and measurements.',
          'How many times you use AI each day, for the daily limit.',
        ],
        'Your phone keeps a copy of your recent data so the app works offline, plus your reminder times and shopping list.',
        'Servers record technical details such as your IP address and the time of a request, for protection and fixing problems.',
      ],
    },
    {
      id: 'use',
      title: 'Why we use it',
      body: [
        'To show your plan, work out your targets, follow your progress, remind you and protect the service. We use it for nothing else.',
        'When you enter health data or upload a file, you agree to this use. You can withdraw by deleting the data or your account.',
      ],
    },
    {
      id: 'ai',
      title: 'Artificial intelligence',
      body: [
        'The AI features run through a company called Anthropic. When you use one, it is sent only what that feature needs:',
        [
          'Uploading a plan or body report: the whole file. If your name is written on it, that goes too.',
          "Meal photo: the photo. We don't store it.",
          "Assistant: your messages, with your goal, preferences, allergies, health conditions, latest weight, and today's plan, meals and water.",
          'Week plan: your goal, gender, preferences, allergies and health conditions, your last plan and the names of its dishes.',
          'Food swaps, calorie estimates, report explanations and weekly summaries: the foods, measurements or numbers involved, and your allergies for swaps.',
        ],
        "We don't send the name or email from your account. Under Anthropic's policy the data isn't used to train its models and is normally deleted within 30 days. It may be kept longer if the content breaks its usage rules or the law requires it.",
        "We don't store your conversation with the assistant.",
        "If you'd rather not use AI, you can enter your plan and measurements and log your meals by hand.",
      ],
    },
    {
      id: 'sharing',
      title: 'Who can reach the data',
      body: [
        "We don't sell your data or share it with advertisers. It only passes through the companies that run the service:",
        [
          'Supabase: sign-in, and storage of files and photos.',
          'MongoDB Atlas: the database.',
          'Render: the server.',
          'Anthropic: the AI features.',
          'Vercel: this website, and GitHub: the download file. The website has no tracking cookies.',
          'Google Fonts: the phone downloads a font from it when making a PDF, without your health data.',
        ],
        "These companies' servers may be outside your country. We may also hand over data if the law requires it.",
        'A report or file you share from the app goes to whoever you choose.',
      ],
    },
    {
      id: 'security',
      title: 'How we protect it',
      body: ['Connections are encrypted. Your files and photos are private and open only through temporary links from your account. Each account sees only its own data. Even so, no service is 100% secure.'],
    },
    {
      id: 'delete',
      title: 'Deleting your account and data',
      body: [
        'In the app: open the menu, choose "Delete account" and enter your password.',
        "If you can't open the app, write to us from your account's email address and ask us to delete it. We'll do it within 30 days.",
        'Deleted at once and for good: your account, health profile, plans, reports, photos and all records.',
        'A random number with no name or email stays for about a day so the account can\'t come back by mistake. Technical traces may remain for a limited time in the logs or backups of the companies that run the service.',
        'You can also delete a single plan, report, photo or record in the app. We keep your data for as long as your account exists.',
      ],
    },
    {
      id: 'rights',
      title: 'Your rights',
      body: ["You can see and change your data in the app, and email us to ask for a copy, ask a question or object to its use. Your country's law may give you more rights."],
    },
    { id: 'age', title: 'Age', body: ['The app is for people aged 16 and over. If we learn that an account belongs to someone younger, we delete it.'] },
    {
      id: 'changes',
      title: 'Changes to this policy',
      body: ["If we change this policy, we update this page and its date. If the change is important, we'll tell you before it starts."],
    },
  ],
  contact: 'To contact us about your data:',
  home: 'Back to the home page',
};

export const privacy: Record<Lang, Privacy> = { ar, en };
export const privacyPath = (lang: Lang) => (lang === 'ar' ? '/privacy' : '/en/privacy');
