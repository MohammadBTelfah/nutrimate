import type { FoodName } from '@/components/Food';

export type Lang = 'ar' | 'en';

type Dish = [food: FoodName, name: string];

export type Content = {
  lang: Lang;
  dir: 'rtl' | 'ltr';
  other: { href: string; label: string; lang: Lang };
  brand: string;
  meta: { title: string; description: string; ogAlt: string };
  skip: string;
  nav: { label: string; how: string; week: string; download: string };
  hero: { title: [string, string]; text: string; more: string };
  sheet: { title: string; rows: { meal: string; time: string; foods: string }[] };
  how: { title: string; steps: { title: string; text: string }[]; reviewAlt: string; todayAlt: string };
  week: { title: string; text: string; note: string; alt: string; shelves: string; day: string; days: Dish[][] };
  download: { title: [string, string]; text: string; apk: string; hint: string; github: string; disclaimer: string };
  notFound: { title: string; text: string; home: string };
};

export const ar: Content = {
  lang: 'ar',
  dir: 'rtl',
  other: { href: '/en', label: 'English', lang: 'en' },
  brand: 'نيوتري ميت',
  meta: {
    title: 'نيوتري ميت: جدول أخصائي التغذية معك وين ما رحت',
    description: 'صوّر جدول أخصائي التغذية، ونيوتري ميت بيحوّله لوجبات بتتابعها كل يوم من تلفونك، بالعربي والإنجليزي.',
    ogAlt: 'جدول أكل معلّق بمغناطيس على باب ثلاجة خضراء، وجنبه: جدولك عالثلاجة. وإنت مش بالبيت.',
  },
  skip: 'انتقل للمحتوى',
  nav: { label: 'أقسام الصفحة', how: 'كيف بيشتغل', week: 'جدول الأسبوع', download: 'التنزيل' },
  hero: {
    title: ['جدولك عالثلاجة.', 'وإنت مش بالبيت.'],
    text: 'صوّر جدول أخصائي التغذية، ونيوتري ميت بيخلّيه معك: شو تاكل، وإيمتى، وقديش ضايلك اليوم.',
    more: 'شوف كيف بيشتغل',
  },
  sheet: {
    title: 'برنامج غذائي',
    rows: [
      { meal: 'الفطور', time: '8:00', foods: 'لبنة، خبز أسمر، خيار' },
      { meal: 'وجبة خفيفة', time: '11:00', foods: 'تفاحة' },
      { meal: 'الغداء', time: '2:00', foods: 'دجاج مشوي، أرز، سلطة' },
      { meal: 'العشاء', time: '7:30', foods: 'شوربة عدس، لبن' },
    ],
  },
  how: {
    title: 'من الورقة لجيبتك',
    steps: [
      { title: 'صوّر الجدول', text: 'صورة أو ملف PDF. الذكاء الاصطناعي بيقرأ الوجبات والكميات والأوقات.' },
      { title: 'راجعه قبل الحفظ', text: 'قارنه بالورقة وصحّح أي غلط. ما بينحفظ إشي قبل ما تأكّد.' },
      { title: 'سجّل وجبتك بكبسة', text: 'أكلت زي الجدول؟ كبسة وحدة، وبتشوف قديش ضايلك لليوم.' },
    ],
    reviewAlt: 'شاشة مراجعة الخطة في التطبيق: الفطور الساعة 8 مع لبنة وخبز أسمر وخيار، وكل خانة قابلة للتعديل.',
    todayAlt: 'الشاشة الرئيسية في التطبيق: هدف اليوم 1,600 سعرة، وضايل 1,020 سعرة.',
  },
  week: {
    title: 'ما قدرت تروح عالأخصائي؟',
    text: 'اطلب جدول 7 أيام. بينكتب على نمط جدولك الأخير وبنفس مستوى السعرات، وبيراعي الحساسية اللي سجّلتها. وبتقدر تنزّله PDF.',
    note: 'هالجدول من الذكاء الاصطناعي ومكتوب عليه هيك. راجعه مع أخصائيك أول ما تقدر.',
    alt: 'شاشة خطة الأسبوع في التطبيق، مع تنبيه إنها معمولة بالذكاء الاصطناعي وزر تنزيل PDF.',
    shelves: 'مثال على أسبوع كامل',
    day: 'اليوم',
    days: [
      [['labneh', 'لبنة وزيت'], ['chicken', 'دجاج مشوي'], ['soup', 'شوربة عدس']],
      [['eggs', 'بيض مسلوق'], ['rice', 'مجدّرة'], ['yogurt', 'لبن وخيار']],
      [['bread', 'زعتر وخبز'], ['fish', 'سمك بالفرن'], ['salad', 'سلطة وجبنة']],
      [['oats', 'شوفان وحليب'], ['stew', 'فاصوليا ورز'], ['eggs', 'بيض وبندورة']],
      [['labneh', 'لبنة وخيار'], ['salad', 'تبولة ودجاج'], ['soup', 'شوربة خضار']],
      [['bread', 'حمص وخبز'], ['stew', 'ملوخية ورز'], ['yogurt', 'لبن وفواكه']],
      [['eggs', 'عجّة بالخضرة'], ['fish', 'صيادية'], ['apple', 'تفاح وجوز']],
    ],
  },
  download: {
    title: ['خلّي الورقة عالثلاجة.', 'والجدول معك.'],
    text: 'وكمان بيذكّرك بالوجبات والميّ، وبيقرأ تقارير InBody، وبيضل يسجّل وجباتك حتى لو انقطع الإنترنت.',
    apk: 'نزّل التطبيق لأندرويد',
    hint: 'ملف APK. بعد التنزيل افتحه، واسمح بالتثبيت لما يسألك التلفون.',
    github: 'الكود على GitHub',
    disclaimer: 'نيوتري ميت بيساعدك تلتزم بجدولك، وما بيحل محل أخصائي التغذية أو الطبيب.',
  },
  notFound: { title: 'الرف فاضي.', text: 'ما لقينا هالصفحة.', home: 'ارجع للرئيسية' },
};

export const en: Content = {
  lang: 'en',
  dir: 'ltr',
  other: { href: '/', label: 'العربية', lang: 'ar' },
  brand: 'NutriMate',
  meta: {
    title: "NutriMate: your dietitian's plan, wherever you are",
    description: "Take a photo of your dietitian's plan and NutriMate turns it into meals you follow every day on your phone, in Arabic and English.",
    ogAlt: "A meal plan held by a magnet on a green fridge door, next to the words: Your meal plan is on the fridge. You're not.",
  },
  skip: 'Skip to content',
  nav: { label: 'Page sections', how: 'How it works', week: 'Week plan', download: 'Download' },
  hero: {
    title: ['Your meal plan is on the fridge.', "You're not."],
    text: "Take a photo of your dietitian's plan and NutriMate keeps it with you: what to eat, when, and how much is left today.",
    more: 'See how it works',
  },
  sheet: {
    title: 'Meal plan',
    rows: [
      { meal: 'Breakfast', time: '8:00', foods: 'Labneh, brown bread, cucumber' },
      { meal: 'Snack', time: '11:00', foods: 'Apple' },
      { meal: 'Lunch', time: '2:00', foods: 'Grilled chicken, rice, salad' },
      { meal: 'Dinner', time: '7:30', foods: 'Lentil soup, yogurt' },
    ],
  },
  how: {
    title: 'From paper to pocket',
    steps: [
      { title: 'Take a photo of the plan', text: 'A photo or a PDF. AI reads the meals, amounts and times.' },
      { title: 'Check it before you save', text: 'Compare it with the paper and fix any mistake. Nothing is saved until you confirm.' },
      { title: 'Log a meal in one tap', text: 'Ate what the plan says? One tap, and you see how much is left for today.' },
    ],
    reviewAlt: "The app's review screen: breakfast at 8:00 with labneh, brown bread and cucumber, every field editable.",
    todayAlt: "The app's home screen: a 1,600 kcal goal for the day with 1,020 kcal left.",
  },
  week: {
    title: "Can't see your dietitian this week?",
    text: 'Ask for a 7-day plan. It follows the style and calorie level of your last plan and takes your saved allergies into account. You can download it as a PDF.',
    note: 'This plan is made by AI and says so. Check it with your dietitian when you can.',
    alt: "The app's week plan screen, with a notice that it was made by AI and a Download PDF button.",
    shelves: 'An example week',
    day: 'Day',
    days: [
      [['labneh', 'Labneh and oil'], ['chicken', 'Grilled chicken'], ['soup', 'Lentil soup']],
      [['eggs', 'Boiled eggs'], ['rice', 'Mujaddara'], ['yogurt', 'Yogurt, cucumber']],
      [['bread', "Za'atar and bread"], ['fish', 'Baked fish'], ['salad', 'Salad and cheese']],
      [['oats', 'Oats with milk'], ['stew', 'Beans and rice'], ['eggs', 'Eggs, tomato']],
      [['labneh', 'Labneh, cucumber'], ['salad', 'Tabbouleh, chicken'], ['soup', 'Vegetable soup']],
      [['bread', 'Hummus and bread'], ['stew', 'Molokhia and rice'], ['yogurt', 'Yogurt and fruit']],
      [['eggs', 'Herb omelette'], ['fish', 'Fish and rice'], ['apple', 'Apple and walnuts']],
    ],
  },
  download: {
    title: ['Leave the paper on the fridge.', 'Take the plan with you.'],
    text: 'It also reminds you about meals and water, reads InBody reports, and keeps logging your meals when the internet drops.',
    apk: 'Download for Android',
    hint: 'An APK file. Open it after downloading, and allow the install when your phone asks.',
    github: 'Code on GitHub',
    disclaimer: "NutriMate helps you follow your plan. It doesn't replace your dietitian or doctor.",
  },
  notFound: { title: 'This shelf is empty.', text: "We couldn't find that page.", home: 'Back to the home page' },
};

export const content = { ar, en };
