import { matchingAllergy } from './kitchen-preferences.mjs';

function catalogText(value) {
  return String(value ?? '').toLowerCase().replaceAll('ё','е').trim().normalize('NFKC').replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
}
const plainBuckwheat = /^(?:(?:крупа )?гречк[аи]|крупа гречнев[а-я]+|гречнев[а-я]+ крупа)(?: ядрица)?$/u;
const yogurtType = /^(?:(?:греч[а-я]*|клубничн[а-я]*|greek|strawberry) )?(?:йогурт|yogh?urt|յոգուրտ)(?= |$)/u;
const drinkingYogurt = /питьев|(?:^| )пит(?= |$)|drinking yoghurt?|yogh?urt drink|ըմպելի/u;
const yogurtAdditions = /клубник|клубнич|малин|персик|ананас|инжир|облепих|банан|черник|ванил|с фрукт|с наполнител|strawberr|raspberr|peach|pineapple|figs?|sea buckthorn|banana|blueberr|vanilla/u;
const productRules = [
  {
    ingredient: /^(?:(?:свеж[а-я]*|спел[а-я]*|очищенн[а-я]*) )*банан[ыа]?(?: (?:свеж[а-я]*|спел[а-я]*|очищенн[а-я]*))*$/u,
    queries: ['банан'],
    match: /^(?:(?:свеж[а-я]*|спел[а-я]*|органическ[а-я]*|fresh|ripe|organic) )*(?:бананы?|bananas?|բանան(?:ներ)?)(?= |$)/u,
    exclude: /(?:^| )(?:суш[а-я]*|вялен[а-я]*|заморож[а-я]*|йогурт[а-я]*|творож[а-я]*|батончик[а-я]*|порошок|dried|frozen|yogh?urt|powder|smoothie|bar|bars)(?= |$)|в шоколаде/u,
    gramsPerPiece: 180,
  },
  {
    ingredient: /^(?:(?:курин[а-я]*|свеж[а-я]*|сыр[а-я]*) )*яйц[оа](?: курин[а-я]*)?$/u,
    queries: ['яйца куриные', 'яйцо куриное', 'яйцо куриное 6', 'яйца 6шт', 'яйцо', 'ձու'],
    match: /^(?:(?:курин[а-я]*|chicken|հավի) )?(?:яйц[оа]|eggs?|ձու|ձվեր)(?= |$)/u,
    exclude: /перепел|quail|լորի|утин|гусин|duck|goose|կաթն|помидор|тома[тд]|tomat|լոլիկ|яичн|меланж|egg powder|egg whites|крошк/u,
    packagedOnly: true,
  },
  {
    ingredient: /^(?:яйц[оа] перепелин[а-я]*|перепелин[а-я]* яйц[оа])$/u,
    queries: ['яйцо перепелиное', 'перепелиные яйца'],
    match: /^(?:перепелин[а-я]* яйц[оа]|яйц[оа] перепелин[а-я]*|quail eggs?|լորի ձու)(?= |$)/u,
    exclude: /мясо|тушк|филе|meat|կաթն|маринован|pickled/u,
    packagedOnly: true,
  },
  {
    ingredient: /^(?:зелень|свежая зелень|зелень свежая|смешанная зелень)$/u,
    queries: ['смешанная зелень', 'зелень', 'петрушка шт', 'укроп шт', 'кинза', 'лук зеленый', 'կանաչի'],
    match: /^(?:смешанная зелень|зелень|петрушка|укроп|кинза|лук зеленый|parsley|dill|cilantro|coriander|green onion|greens mix|կանաչի|սամիթ|մաղադանոս|համեմ)(?= |$)/u,
    exclude: /сушен|dried|семен|seeds?|приправа|пряности|spice|seasoning|(?:^| )(?:морская )?соль|salt|мельниц|бок чой|пак чой|bok choy|салат|lettuce|шпинат|spinach|сыр|cheese|чипс|chips|соус|sauce|масло/u,
    gramsPerPiece:40,
  },
  {
    ingredient: /^(?:зеленый лук|лук зеленый|лук зеленый свежий)$/u,
    queries: ['лук зеленый'],
    match: /(?:^| )(?:лук зеленый|green onion)(?= |$)/u,
    exclude: /чипс|chips|сушен|dried|приправа|seasoning|снэк|snack/u,
  },
  {
    ingredient: /^(?:лук|лук репчатый|репчатый лук|лук белый|белый лук)$/u,
    queries: ['лук репчатый', 'лук армянский', 'лук', 'սոխ', 'onion'],
    match: /^(?:(?:репчат[а-я]*|очищенн[а-я]*)? ?лук|(?:bulb |yellow |white |red )?onions?|սոխ)(?= |$)/u,
    gramsPerPiece: 110,
    exclude: /порей|порея|leek|պրաս|лук зелен|green onion|scallion|shallot|шалот|чипс|chips|кольц[а-я]*|rings?|маринован|pickled|сушен|dried|приправа|seasoning/u,
  },
  {
    ingredient: /^(?:помидор[а-я]*|свежие помидор[а-я]*|томат[а-я]*|свежие томат[а-я]*)$/u,
    queries: ['помидоры кг', 'помидоры 500г', 'помидоры шт', 'помидоры', 'томаты', 'լոլիկ', 'tomato'],
    match: /^(?:помидор[а-я]*|томат[а-я]*|tomatoes?|լոլիկ(?:ներ)?)(?= |$)/u,
    exclude: /паст[а-я]*|paste|чипс|chips|сок|juice|соус|sauce|кетчуп|ketchup|вялен|сушен|dried|маринован|(?:^| )(?:мар|суш|ж б|конс)(?= |$)|солен|pickled|консерв|canned|в соб(?:ственном)? сок|протерт|пассата|passata/u,
    gramsPerPiece:120,
  },
  {
    ingredient: /^(?:свеж[а-я]* )?(?:огурец|огурцы|огурца)(?: свеж[а-я]*)?$/u,
    queries: ['огурцы', 'огурец'],
    match: /^(?:огурец|огурцы|cucumbers?|վարունգ)(?= |$)/u,
    exclude: /маринован|солен|консерв|(?:^| )мар(?= |$)|marinated|pickled|canned|черри|cherry|корнишон|gherkin|семен|seed|мыл|soap|дезодоран|deodorant/u,
    gramsPerPiece: 150,
  },
  {
    ingredient: /^(?:картофель|картошка)$/u,
    queries: ['картофель', 'картофель армянский', 'картофель красный'],
    gramsPerPiece:150,
    match: /^(?:картофел[а-я]*|potatoes?)(?= |$)/u,
    exclude: /сладк|sweet potato|батат|фри|fries|чипс|chips|пюре|puree|жарен|grilled|заморожен|frozen|крахмал|starch/u,
  },
  {
    ingredient: /^(?:морковь|морковка)$/u,
    queries: ['морковь'],
    gramsPerPiece:75,
    match: /^(?:морков[а-я]*|carrots?)(?= |$)/u,
    exclude: /сок|juice|свежевыжат|cake|торт|пюре|puree|детск[а-я]* питани/u,
  },
  {
    ingredient: /^(?:чеснок|зубчик чеснока)$/u,
    queries: ['чеснок', 'чеснок кг', 'սխտոր'],
    gramsPerPiece: 55,
    match: /^(?:чеснок|garlic)(?= |$)/u,
    exclude: /гранулир|порош|сушен|dried|powder|маринован|pickled|горчиц|соус|sauce|чипс|chips/u,
  },
  {
    ingredient: /^(?:сладкий перец|перец сладкий|болгарский перец|перец болгарский)$/u,
    queries: ['перец сладкий', 'перец болгарский'],
    gramsPerPiece:150,
    match: /^(?:перец сладк[а-я]*|сладк[а-я]* перец|перец болгарск[а-я]*|болгарск[а-я]* перец|sweet pepper|bell pepper)(?= |$)/u,
    exclude: /черн|black|молот|ground|остр|чили|chili|паприк|paprika|чипс|chips|соус|sauce|паста|paste/u,
  },
  {
    ingredient: /^(?:шампиньон[а-я]*|свежие шампиньон[а-я]*)$/u,
    queries: ['шампиньоны'],
    match: /^(?:шампиньон[а-я]*|champignons?|button mushrooms?)(?= |$)/u,
    exclude: /сушен|dried|маринован|pickled|консерв|canned|суп|soup|паштет|pate|чипс|chips/u,
  },
  {
    ingredient: /^(?:куриное филе|филе куриное|куриная грудка|грудка куриная)$/u,
    queries: ['куриное филе', 'куриная грудка', 'chicken breast'],
    match: /^(?:(?:филе|грудка) курин[а-я]*|курин[а-я]* (?:филе|грудка)|chicken (?:fillet|breast)|(?:fillet|breast) chicken)(?= |$)/u,
    exclude: /копчен|smoked|сосиск|колбас|sausage|наггетс|nugget|котлет|cutlet|маринован|marinated/u,
  },
  {
    ingredient: /^(?:курица|куриное мясо|мясо куриное)$/u,
    queries: ['курица', 'мясо куриное', 'chicken'],
    match: /^(?:куриц[а-я]*|мясо курин[а-я]*|курин[а-я]* мясо|chicken)(?= |$)/u,
    exclude: /копчен|smoked|гриль|grilled|жарен|fried|сосиск|колбас|sausage|наггетс|nugget|котлет|cutlet|суп|soup|лапша|noodles?|чипс|chips/u,
  },
  {
    ingredient: /^(?:говядина|говяжье мясо|мясо говяжье)$/u,
    queries: ['мясо говяжье', 'говядина', 'филе говяжье'],
    match: /^(?:говядин[а-я]*|мясо говяж[а-я]*|говяж[а-я]* мясо|филе говяж[а-я]*|beef)(?= |$)/u,
    exclude: /тушен|stew|копчен|smoked|пастрами|pastrami|колбас|sausage|суп|soup|лапша|noodles?|чипс|chips|пирож|dumpling|консерв|canned/u,
  },
  {
    ingredient: /^(?:свинина|свиное мясо|мясо свиное)$/u,
    queries: ['филе свиное', 'мясо свиное', 'свинина'],
    match: /^(?:свинин[а-я]*|свин[а-я]* мясо|мясо свин[а-я]*|филе свин[а-я]*|pork)(?= |$)/u,
    exclude: /тушен|stew|копчен|smoked|колбас|sausage|суп|soup|лапша|noodles?|чипс|chips|джерк|jerky|палочк|sticks|консерв|canned/u,
  },
  ...[
    [/^овсян[а-я]* (?:хлопья|крупа)$/u, ['овсяные хлопья','овсянка','oat flakes'],
      /^(?:овсян[а-я]* (?:хлопья|крупа)|хлопья овсян[а-я]*|(?:rolled )?oats|oat flakes|վարսակ)(?= |$)/u, /мука|печен|молоко|flour|cookies|milk/u],
    [/^(?:(?:красная|зеленая) )?чечевица(?: красная| зеленая)?$/u, ['чечевица красная','чечевица','lentils','ոսպ'],
      /^(?:(?:красная|зеленая) чечевица|чечевица|(?:red |green )?lentils|ոսպ)(?= |$)/u, /суп|soup|консерв|canned|мука|flour/u],
    [/^(?:нут(?: консерв[а-я]*)?)$/u, ['нут консервированный','нут конс','нут','chickpeas canned'],
      /^(?:нут|турецкий горох|(?:canned )?chickpeas|սիսեռ)(?= |$)/u, /мука|хумус|hummus|flour/u],
    [/^(?:говядина без кости)$/u, ['говядина без кости','мясо без кости','филе говяжье','boneless beef'],
      /^(?=.*(?:говя|beef))(?=.*(?:без кости|б к|boneless|филе|fillet|вырезка|tenderloin))/u, /консерв|копч|котлет|марин|canned|smoked|sausage/u],
    [/^(?:креветки(?: очищенн[а-я]*| замороженн[а-я]*)*)$/u, ['креветки очищенные','креветки чищ','креветки','shrimp peeled'],
      /^(?:креветк[а-я]*|(?:frozen |peeled )?shrimp|prawns)(?= |$)/u, /сушен|чипс|паниров|снек|консерв|dried|breaded/u],
    [/^(?:капуста(?: белокочанная)?|белокочанная капуста)$/u, ['капуста белокочанная','капуста','cabbage','կաղամբ'],
      /^(?:(?:белокочанная )?капуста|(?:white )?cabbage|կաղամբ)(?= |$)/u, /пекин|морск|квашен|цветн|броккол|краснокочан|брюссель|салат|pickled|seaweed|red cabbage|cauliflower/u],
    [/^яблок[оаи]$/u, ['яблоко кг','яблоко','apple','խնձոր'],
      /^(?:яблок[оаи]|apples?|խնձոր)(?= |$)/u, /сушен|пюре|сок|в карамели|dried|juice|puree/u],
    [/^творог(?: натуральный)?$/u, ['творог','curd','կաթնաշոռ'],
      /^(?:творог|curd|cottage cheese|կաթնաշոռ)(?= |$)/u, /творожн[а-я]* масс|сгущ|изюм|клубник|ванил|yogh?urt|strawberr|raisins|ванилин/u],
    [/^(?:цельнозерновой хлеб|хлеб цельнозерновой)$/u, ['хлеб цельнозерновой','цельнозерновой','whole grain bread'],
      /^(?=.*(?:хлеб|bread))(?=.*(?:цельнозернов|whole grain|wholemeal|whole wheat))/u, /хлебц|crackers|сухар/u],
    [/^(?:(?:черный|молотый) )*перец(?: черный| молотый)*$/u, ['перец черный молотый','перец черный','black pepper'],
      /^(?=.*(?:перец|pepper))(?=.*(?:черный|black))/u, /горош|peppercorns|смесь|mix/u],
  ].map(([ingredient,queries,match,exclude]) => ({ingredient,queries,match,exclude})),
  {
    ingredient: /^(?:рис|белый рис|рис белый|круглозерный рис|рис круглозерный|длиннозерный рис|рис длиннозерный)$/u,
    queries: ['рис', 'рис круглозерный', 'рис длиннозерный'],
    match: /^(?:рис(?: бел[а-я]*| круглозерн[а-я]*| длиннозерн[а-я]*| тайландск[а-я]*)?|rice|basmati)(?= |$)/u,
    exclude: /мука|flour|молоко|milk|лапша|noodles?|чипс|chips|хлеб|bread|рисов[а-я]* бумаг|rice paper|пудинг|pudding|корм|pet food/u,
  },
  {
    ingredient: /^(?:соль|соль поваренная|соль морская|соль йодированная)$/u,
    queries: ['соль', 'соль поваренная', 'соль йодированная'],
    match: /^(?:соль|salt)(?= |$)/u,
    exclude: /для ванн|bath|посудомоечн|dishwasher|солев[а-я]* ламп|salt lamp|мыло|soap|корм|pet food/u,
  },
  {
    ingredient: /^(?:сахар|сахар белый|сахар песок|сахар песочный)$/u,
    queries: ['сахар', 'сахар песок', 'сахар белый'],
    match: /^(?:сахар[а-я]*|sugar)(?= |$)/u,
    exclude: /пудр|powdered|сироп|syrup|заменител|sweetener|сахарозамен/u,
  },
  {
    ingredient: /^(?:лимон|лимоны|свежий лимон)$/u,
    queries: ['лимон кг', 'лимон', 'կիտրոն', 'lemon'],
    gramsPerPiece: 90,
    match: /^(?:лимон(?:ы|а)?|lemons?|կիտրոն(?:ներ)?)(?= |$)/u,
    exclude: /лайм|lime|лимонад|lemonade|вода|water|напит|drink|сок|juice|ароматиз|flavou?r|чай|tea|конфет|candy/u,
  },
  {
    ingredient: /^(?:мед|мед натуральный|натуральный мед)$/u,
    queries: ['мед натуральный', 'мед'],
    match: /^(?:мед|honey)(?= |$)/u,
    exclude: /искусствен|artificial|сироп|syrup|медовик|торт|cake|напит|drink|космет|cosmetic/u,
  },
  {
    ingredient: plainBuckwheat,
    queries: ['крупа гречневая', 'гречка'],
    match: /^(?:(?:крупа )?(?:гречк[а-я]*|гречнев[а-я]*)|buckwheat|հնդկացորեն)(?= |$)/u,
    exclude: /хлоп[ьъ]я|пюре|каша|мука|лапш|макарон|flour|flakes|porridge|noodles/u,
  },
  {
    ingredient: /^(?:(?:сух[а-я]+ )?(?:паста|макароны|макаронные изделия))$/u,
    queries: ['макароны', 'спагетти'],
    match: /^(?:макарон[а-я]*|спагетти|пенне|фузилли|фарфалле|тальятелле|вермишел[а-я]*|pasta|spaghetti|penne|fusilli|մակարոն[ա-ֆ]*)(?= |$)/u,
    exclude: /чаман|томатн[а-я]* паста|tomato paste|peanut|орехов[а-я]* паста|арахис|мисо|тахин|быстрого приготов|instant/u,
  },
  {
    ingredient: /^(?:лапша (?:для )?рамен[а-я]*|рамен[а-я]*(?: .*)?)$/u,
    queries: ['лапша для рамена', 'рамен'],
    match: /^(?:(?:лапша (?:для )?)?рамен[а-я]*|(?:noodles )?ramen|ռամեն)(?= |$)/u,
    exclude: /доширак|роллтон|дошик|суп лапша|лапша суп|быстрого приготов|instant|со вкусом|приправ|doshirak|rollton/u,
  },
  {
    ingredient: /^(?:коровье )?молоко(?: коровье)?$/u,
    queries: ['молоко 200мл', 'молоко 200', 'молоко', 'կաթ'],
    liquidDairy:true,
    match: /^(?:(?:коровье|пастеризованн[а-я]*|ультрапастеризованн[а-я]*) )?(?:молоко|milk|կաթ)(?= |$)/u,
    exclude: /сгущ|порош|сух[а-я]* молоко|козь|растительн|кокос|овсян|миндал|соев|рисов|фундуч|condensed|powder|goat|coconut|oat|almond|soya?|rice|flavou?r/u,
  },
  {
    ingredient: /^(?:клубничн[а-я]* йогурт|йогурт (?:с клубникой|клубничн[а-я]*|клубника|со вкусом клубники))$/u,
    queries: ['йогурт клубника', 'йогурт клубничный'],
    match: yogurtType,
    qualifier: /клубник|клубнич|strawberr|ելակ/u,
    exclude: drinkingYogurt,
    allowFlavor: true,
  },
  {
    ingredient: /^(?:(?:натуральн[а-я]*|греческ[а-я]*) йогурт|йогурт (?:натуральн[а-я]*|греческ[а-я]*|без добавок|без сахара))$/u,
    queries: ['йогурт натуральный', 'йогурт греческий', 'йогурт без добавок'],
    match: yogurtType,
    qualifier: /натуральн|греческ|(?:^| )греч(?= |$)|без (?:добавок|сахара)|plain|greek|natural|հունական/u,
    exclude: new RegExp(`${yogurtAdditions.source}|${drinkingYogurt.source}|сладк|sweetened`, 'u'),
  },
  {
    ingredient: /^сметана$/u,
    queries: ['сметана'],
    match: /^(?:сметана|sour cream|թթվասեր)(?= |$)/u,
    exclude: /сметанн[а-я]* продукт|соус|sauce|сух[а-я]* сметан|powder/u,
  },
  {
    ingredient: /^слабосолен[а-я]* рыба(?: филе(?: без кожи)?(?: готов[а-я]* к употреблению)?)?$/u,
    queries: ['лосось слабосоленый', 'форель слабосоленая', 'филе семги слабосоленое'],
    match: /^(?:(?:филе|слабосолен[а-я]*|lightly salted|slightly salted) )*(?:семга|лосос[а-яь]*|форел[а-яь]*|salmon|trout|սաղմոն[ա-ֆ]*|իշխան[ա-ֆ]*)(?= |$)/u,
    qualifier: /(?=.*(?:слабосолен|малосолен|(?:^| )с с(?= |$)|(?:lightly|slightly) salted|թույլ աղ))(?=.*(?:филе|нарезк|(?:^| )нар(?= |$)|fillet|sliced|ֆիլե|կտրատ))/u,
    exclude: /с кожей|skin on|сушен|(?:^| )суш(?= |$)|вялен|заморожен|(?:^| )зам(?= |$)|frozen|dried|тушка|стейк|икра|хребет|салат|снек|snack|в желе/u,
    checkSkin: true,
  },
  {
    ingredient: /^(?:свеж[а-я]* )?укроп(?: свеж[а-я]*)?$/u,
    queries: ['укроп шт', 'укроп', 'dill', 'սամիթ'],
    match: /^(?:укроп|dill|սամիթ)(?= |$)/u,
    exclude: /сушен|dried|семен|seeds?|соус|sauce/u,
    gramsPerPiece: 40,
  },
  {
    ingredient: /^сливки(?: для (?:соуса|готовки))?$/u,
    queries: ['сливки', 'cream', 'սերուցք'],
    cookingCream:true,
    match: /^(?:сливки|(?:sauce |cooking )?cream|սերուցք)(?= |$)/u,
    liquidDairy: true,
    exclude: /взбиты?|(?:^| )взб(?= |$)|аэрозоль|морожен|кокос|растительн|крем сыр|cream cheese|sour cream|сметан|dessert|сух[а-я]* сливки|сливки сух[а-я]*|whipped|spray|powder|ice cream|coconut/u,
  },
  {
    ingredient: /^(?:пшеничная мука|мука(?: пшеничная)?)$/u,
    queries: ['мука', 'мука пшеничная'],
    match: /^(?:пшеничн[а-я]* мука|мука|(?:wheat )?flour|ալյուր)(?= |$)/u,
    exclude: /нутов|рисов|овся|греч|кукуруз|ржан|кокос|миндал|льня|блинн|без глютен|(?:^| )б г(?: |$)|(?:chickpea|rice|oat|buckwheat|corn|rye|coconut|almond) flour|gluten free/u,
  },
  {
    ingredient: /^(?:растительное масло|масло растительное)$/u,
    queries: ['масло подсолнечное', 'масло оливковое', 'масло кукурузное', 'масло рапсовое'],
    match: /(?:^| )(?:масло подсолнечн[а-я]*|подсолнечн[а-я]* масло|масло оливков[а-я]*|оливков[а-я]* масло|масло кукурузн[а-я]*|кукурузн[а-я]* масло|масло рапсов[а-я]*|рапсов[а-я]* масло|sunflower oil|olive oil|corn oil|canola oil|rapeseed oil)(?= |$)/u,
    exclude: /сливочн|butter|топлен|ghee|кокос|coconut|эфирн|essential|космет|для волос|hair|massage|массаж|рыбий жир|fish oil|смазочн/u,
  },
  {
    ingredient: /^(?:твердый сыр|сыр твердый|полутвердый сыр|сыр полутвердый)$/u,
    queries: ['сыр твердый', 'сыр полутвердый', 'сыр гауда', 'сыр голландский', 'сыр мааздам', 'сыр чеддер', 'сыр эдам'],
    match: /(?:^| )(?:п твердый|полутвердый|твердый|гауда|голландский|мааздам|маасдам|чеддер|эдам|пармезан|пекорино|грана падано|эмменталь|эмменталер|российский|костромской|пошехонский|швейцарский|gouda|dutch|maasdam|cheddar|edam|parmesan|parmigiano|pecorino|grana padano|emmental|emmentaler|russian|kostroma|swiss)(?= |$)/u,
    exclude: /(?:^| )(?:плавлен[а-я]*|processed|крем сыр|cream cheese|сырный продукт|мягк[а-я]* сыр|soft cheese|моцарелл[а-я]*|mozarella|буррат[а-я]*|burrata|страчателл[а-я]*|stracciatella|рикотт[а-я]*|ricotta|творог|cottage cheese|фет[а-я]*|фета|брынз[а-я]*|чанах|сулугуни|адыгейск[а-я]*|сырок|чипс[а-я]*|chips)(?= |$)/u,
  },
  ...[
    ['пармезан', 'пармезан|parmesan|parmigiano|պարմեզան'],
    ['пекорино', 'пекорино|pecorino'],
    ['грана падано', 'грана падано|grana padano'],
  ].map(([cheese, labels]) => ({
    ingredient: new RegExp(`^(?:сыр )?${cheese}$`, 'u'),
    queries: [cheese],
    match: new RegExp(`^(?:(?:сыр|cheese|պանիր|тертый|grated) )*(?:${labels})(?= |$)`, 'u'),
    exclude: /крем сыр|cream cheese|плавлен|processed cheese|сырный продукт|сырный соус|cheese sauce|оливк|olive|сосиск|колбас|sausage/u,
    grateAtHome: true,
  })),
];
const unrelatedProductTypes = [
  /(?:^| )(?:шок|шоколад[а-я]*|киндер|kinder|chocolate|շոկոլադ[ա-ֆ]*)(?= |$)|сюрприз|surprise/u,
  /(?:^| )(?:печенье|вафл[а-я]*|конфет[а-я]*|пирог[а-я]*|торт[а-я]*|кекс[а-я]*|cookies?|cand(?:y|ies)|waffles?|cakes?)(?= |$)/u,
  /(?:^| )(?:чипс[а-я]*|сухарик[а-я]*|chips|crackers)(?= |$)/u,
  /(?:^| )(?:жев рез|жевательн[а-я]* резин[а-я]*|жвачк[а-я]*|chewing gum|bubble ?gum)(?= |$)/u,
  /(?:^| )(?:кукур пал|кукурузн[а-я]* палочк[а-я]*|corn sticks|corn puffs)(?= |$)/u,
  /(?:^| )(?:хлеб[а-я]*|булочк[а-я]*|bread)(?= |$)/u,
  /(?:^| )(?:сок[ауи]?|нектар[а-я]*|сироп[а-я]*|juice|nectar|syrup)(?= |$)/u,
  /(?:^| )(?:пюре|puree|детск[а-я]* питани[а-я]*|baby food)(?= |$)/u,
  /(?:^| )(?:корм[а-я]*|pet food|cat food|dog food)(?= |$)/u,
  /лимонов[а-я]*(?:жим|давил)|соковыжим|(?:citrus|lemon) (?:juicer|squeezer|press)|губчат[а-я]* патрон|(?:стрел[а-я]*|патрон[а-я]*) для лука|foam (?:dart|bullet)|(?:^| )(?:archery|crossbow|арбалет)(?= |$)/u,
  /(?:посудомоечн|стиральн|моющ[а-я]* средств|косметич|для ванн|шампун|зубн[а-я]* паста|toothpaste|detergent)/u,
  /(?:^| )(?:свеч[а-я]*|декор[а-я]*|игрушк[а-я]*|муляж[а-я]*|сувенир[а-я]*|candle|candles|toy|toys|decoration)(?= |$)/u,
  /(?:^| )\d+\s*(?:см|мм|cm|mm)(?= |$)/u,
  /(?:^| )(?:копчен[а-я]*|подкопч[а-я]*|smoked)(?= |$)/u,
  /(?:^| )(?:рассол[а-я]*|маринован[а-я]*|маринад[а-я]*|brine|pickled|marinated)(?= |$)/u,
];
const flavorDescription = /со вкусом|со вкус[а-я]* |ароматизатор|flavou?red/u;
const preparationWords = /^(?:терт|натерт|измельчен|нарезан)[а-я]+$/u;
const neutralCatalogWords = /^(?:свеж[а-я]+|спел[а-я]+|натуральн[а-я]+|органическ[а-я]+|отборн[а-я]+|fresh|ripe|natural|organic)$/u;
const neutralCatalogDetails = new Set([
  'армянский','армянская','армянское','armenian','local','gl',
  'молодой','молодая','молодое','young','красный','красная','красное','red',
  'белый','белая','белое','white','розовый','розовая','розовое',
  'очищенный','очищенная','очищенное','peeled','нарезанный','нарезанная','нарезанное','sliced',
  'тертый','тертая','тертое','grated','вакуум','вакуумный','вакуумная','vacuum',
  'в','у','и','или','для','со','из','с','на','по',
]);
function isNeutralCatalogWord(word) {
  return neutralCatalogWords.test(word) || neutralCatalogDetails.has(word)
    || /^(?:\d+(?:[,.]\d+)?(?:кг|гр?|мл|л|шт|уп|kg|g|ml|l|pcs?)?|кг|гр?|мл|л|шт|уп|kg|g|ml|l|pc|pcs)$/u.test(word);
}

function storeIngredientKey(item) {
  const name = catalogText(item.name);
  return plainBuckwheat.test(name) ? 'buckwheat' : name;
}
function catalogWordStem(word) {
  return word.replace(/([а-я]{3,})(?:иями|ами|ями|ыми|ими|ого|ему|ому|ой|ый|ий|ая|яя|ое|ее|ые|ие|ов|ев|ом|ем|ах|ях|[аяеуюыиь])$/u, '$1');
}
const fishSpecies = [
  ['лосось', /лосос|семг|salmon|սաղմոն/u],
  ['форель', /форел|trout|իշխան/u],
  ['скумбрия', /скумбр|mackerel|սկումբրիա/u],
  ['дорадо', /дорад|sea bream|դորադ/u],
  ['треска', /треск|(?:^| )cod(?= |$)|ձողաձուկ/u],
  ['карп', /(?:^| )(?:карп[а-я]*|carp|կարպ)(?= |$)/u],
];
function fishPurchaseRule(name) {
  const species = fishSpecies.find(([, match]) => match.test(name));
  if (!species) return null;
  const [query, match] = species;
  const salted = /(?:слабо|мало)солен|(?:lightly|slightly) salted|(?:^| )с с(?= |$)/u;
  const sliced = /нарез|(?:^| )нар(?= |$)|sliced|կտրատ/u;
  const fillet = /филе|fillet|ֆիլե/u;
  const whole = /целиком|цел[аы][яй]|тушк|whole|ամբողջ/u;
  const sideProducts = /икра|roe|голов[аы]|хребет|fish stock|салат|снек|рыбий жир|котлет|сушен|копч|(?:^| )[хг] к(?= |$)|smoked|вялен/u;
  const canned = /консерв|(?:^| )конс(?= |$)|canned|պահածո/u;
  const names = query === 'лосось' ? ['лосось', 'семга', 'salmon', 'սաղմոն'] : [query];
  if (canned.test(name)) return {
    queries: names.flatMap(label => [label+' консервированный',label+' консервы']),
    match:new RegExp('(?=.*(?:'+match.source+'))(?=.*(?:'+canned.source+'|в собственном соку|in brine))','u'),
    exclude:sideProducts,
  };
  if (whole.test(name)) return {
    queries:[query + ' целая', query + ' тушка', query],
    match: new RegExp('(?=.*(?:' + match.source + '))(?=.*(?:' + whole.source + '))', 'u'),
    exclude: new RegExp([salted, sliced, fillet, sideProducts, canned, /стейк|steak/u].map(pattern => pattern.source).join('|'), 'u'),
  };
  if (salted.test(name) || sliced.test(name) || fillet.test(name)) {
    const required = [match, ...(salted.test(name) ? [salted] : []),
      ...(sliced.test(name) ? [sliced] : fillet.test(name) ? [fillet] : [])];
    const form = [salted.test(name) ? 'слабосоленый' : '', sliced.test(name) ? 'нарезка' : fillet.test(name) ? 'филе' : ''].filter(Boolean).join(' ');
    return {queries:[...names.flatMap(label => [form + ' ' + label, label + ' ' + form]),...names], match:new RegExp(required.map(pattern => '(?=.*(?:' + pattern.source + '))').join(''), 'u'),
      exclude:new RegExp([sideProducts, canned, ...(salted.test(name) ? [] : [salted, /маринован|marinated/u])].map(pattern => pattern.source).join('|'), 'u'),
      checkSkin:fillet.test(name)};
  }
  return null;
}
const preparedFoodFamilies = [
  [/^(?:пельмен[а-я]*|pelmeni|պելմենի)$/u, ['пельмени', 'պելմենի']],
  [/^(?:вареник[а-я]*|vareniki|վարենիկ[ա-ֆ]*)$/u, ['вареники', 'վարենիկի']],
  [/^(?:хинкал[а-я]*|khinkali|խինկալի)$/u, ['хинкали', 'խինկալի']],
  [/^(?:манты|мантов|мантыш[а-я]*|mant[yi]|մանթի)$/u, ['манты', 'մանթի']],
  [/^(?:наггетс[а-я]*|nuggets?|նագետս[ա-ֆ]*)$/u, ['наггетсы', 'nuggets']],
  [/^(?:сырник[а-я]*|syrniki|սիրնիկ[ա-ֆ]*)$/u, ['сырники', 'syrniki']],
];
const purchaseDescriptions = /^(?:заморож[а-я]*|свежеморож[а-я]*|готов[а-я]*|полуфабрикат[а-я]*|(?:зам|с м)|frozen|ready to cook|սառեցված|կիսաֆաբրիկատ)$/u;
const fillingPatterns = [
  [/говя|гов(?: |$)|теля|тел(?: |$)|ангус|beef|veal|տավար|հորթ/u, /говя|гов(?: |$)|теля|тел(?: |$)|ангус|beef|veal|տավար|հորթ/u],
  [/курин|куриц|chicken|հավի/u, /курин|куриц|кур(?: |$)|chicken|հավի/u],
  [/свин|pork|խոզ/u, /свин|pork|խոզ/u],
  [/картош|картофел|potato|կարտոֆիլ/u, /картош|картофел|potato|կարտոֆիլ/u],
  [/творог|творож|cottage cheese|կաթնաշոռ/u, /творог|творож|cottage cheese|կաթնաշոռ/u],
  [/вишн|cherr|բալ/u, /вишн|cherr|բալ/u],
];
function preparedFoodRule(name) {
  const words = name.split(' ');
  const family = preparedFoodFamilies.find(([match]) => words.some(word => match.test(word)));
  if (!family) return null;
  const [match, queries] = family;
  const term = new RegExp(match.source.slice(1, -1), 'u');
  const withoutDescription = name.replace(/(?:^| )глубокой заморозки(?= |$)/u, ' ').split(' ').filter(word => word && !purchaseDescriptions.test(word));
  const kind = withoutDescription.find(word => match.test(word));
  const tokens = withoutDescription.filter(word => word !== kind && !isNeutralCatalogWord(word));
  const required = fillingPatterns.filter(([pattern]) => pattern.test(name)).map(([, qualifier]) => qualifier);
  const knownFilling = word => fillingPatterns.some(([pattern]) => pattern.test(word)) || /^(?:начинк[а-я]*|мяс[а-я]*)$/u.test(word);
  const essential = tokens.filter(word => !knownFilling(word)).map(catalogWordStem);
  return {
    queries: [...new Set([...(tokens.length ? [withoutDescription.join(' ')] : []), ...queries])],
    match: new RegExp('^(?:(?:заморож[а-я]*|зам|готов[а-я]*|frozen|սառեցված) )*(?:' + term.source + ')(?= |$)', 'u'),
    exclude: /(?:^| )(?:мука|корж[а-я]*|смес[ьи]|паниров[а-я]*|тесто|соус|приправа|форма|flour|mix|dough|sauce|seasoning)(?= |$)|для лепки/u,
    qualifier: required.length ? new RegExp(required.map(pattern => '(?=.*(?:' + pattern.source + '))').join(''), 'u') : null,
    terms: essential,
  };
}
function storeSearchCriteria(item, recipeTitle = '') {
  const name = catalogText(item.name);
  const withoutPercent = catalogText(item.name.replace(/\([^)]*\)/gu, ' ').replace(/\d+(?:[,.]\d+)?\s*%/gu, ''));
  const baseName = withoutPercent.split(' ').filter(word => !preparationWords.test(word) && !neutralCatalogWords.test(word)).join(' ') || name;
  const recipeName = catalogText(recipeTitle);
  const isChanRamenDish = /(?:^| )(?:чан рамен|chan ramyon|չան ռամյոն)(?: |$)/u.test(recipeName);
  const isRamenIngredient = /(?:^| )(?:лапша|рамен|ramen|ռամեն|noodles?)(?: |$)/u.test(baseName);
  const chanRamenRule = isChanRamenDish && isRamenIngredient ? {
    queries: ['чан рамен', 'чан рамён', 'chan ramyon', 'չան ռամյոն'],
    match: /(?:^| )(?:чан рамен|chan ramyon|չան ռամյոն)(?= |$)/u,
    exclude: /(?!)/u,
  } : null;
  let rule = chanRamenRule || fishPurchaseRule(withoutPercent) || productRules.find(rule => rule.ingredient.test(baseName) || rule.ingredient.test(withoutPercent)) || preparedFoodRule(baseName);
  if (rule && /(?:^| )нут(?: |$)/u.test(baseName)) {
    const canned = /консерв|(?:^| )конс(?= |$)|canned|պահածո|банке|in brine/u;
    rule = /консерв/u.test(baseName) ? {...rule,qualifier:canned} : {...rule,exclude:new RegExp(rule.exclude.source+'|'+canned.source,'u')};
  }
  if (rule && /кревет/u.test(baseName) && /очищенн/u.test(withoutPercent)) {
    rule = {...rule,qualifier:/очищ|чищен|без панцир|peeled/u};
  }
  const words = baseName.split(' ').filter(word => /\p{L}{2}/u.test(word) && !/^(?:и|или|для|со|из|с|в|на|по)$/u.test(word) && !neutralCatalogWords.test(word));
  const fat = fatLabels(item.name)[0];
  const excluded = unrelatedProductTypes.filter(pattern => !pattern.test(name));
  if (!rule?.allowFlavor && !flavorDescription.test(name)) excluded.push(flavorDescription);
  return {
    rule, fat, excluded, terms: chanRamenRule ? ['чан', 'рамен'] : words.map(catalogWordStem),
    queries: rule?.cookingCream && fat ? ['сливки '+fat+'%', 'сливки '+fat, 'cream '+fat, 'սերուցք '+fat, ...rule.queries] : rule?.queries ?? [fat || /(?:^| )(?:без|со|в|или)(?: |$)/u.test(baseName) ? item.name : baseName],
  };
}
function storeSearchAlternatives(item, recipeTitle) {
  return item.name.split(/\s+или\s+(?![^()]*\))/iu)
    .map(name => name.trim()).filter(Boolean)
    .map(name => storeSearchCriteria({...item, name}, recipeTitle));
}
function storeProductHint(item, products) {
  if (products.some(product => product.substitute)) {
    return 'Замена для соуса или супа: сливки близкой жирности. Сливки 20% по этому адресу не нашлись.';
  }
  const {rule} = storeSearchCriteria(item);
  if (rule?.checkSkin && catalogText(item.name).includes('без кожи')
    && products.some(product => !productCatalogNames(product).some(name => /без кожи|skinless|skin off/u.test(catalogText(name))))) {
    return 'Если на карточке не указано «без кожи», проверь упаковку перед покупкой.';
  }
  return rule?.grateAtHome && catalogText(item.name).split(' ').some(word => preparationWords.test(word))
    ? 'Можно взять цельный сыр и натереть дома.'
    : '';
}
function productCatalogNames(product) {
  // nameTranslated is a partial translation of a store name: it never becomes the title, but its words
  // count for exclusions, fat labels and pack sizes.
  return [product.nameRu, product.nameEn, product.nameArm, product.nameTranslated].filter(Boolean);
}
function catalogProductIdentity(title, terms) {
  // Brands between the main product and its qualifiers do not change the identity.
  const withoutBrands = title.replace(/"([^"]+)"|«([^»]+)»|“([^”]+)”/gu, (quoted, straight, angled, curly) => {
    const words = catalogText(straight || angled || curly).split(' ').map(catalogWordStem);
    return words.some(word => terms.includes(word)) ? quoted : ' ';
  });
  return catalogText(withoutBrands).split(' ').filter(word => !isNeutralCatalogWord(word));
}
function matchesProductIdentity(title, terms) {
  const required = new Set(terms);
  if (!required.size) return false;
  for (const word of catalogProductIdentity(title, terms)) {
    const stem = catalogWordStem(word);
    if (terms.includes(stem)) required.delete(stem);
    else if (!isNeutralCatalogWord(word)) return false;
  }
  return !required.size;
}
function fatLabels(title) {
  return Array.from(title.normalize('NFKC').matchAll(/(\d+(?:[,.]\d+)?)\s*%/gu), match => Number(match[1].replace(',', '.')));
}
function matchesStoreIngredient(product, {rule, fat, excluded, terms, similarFat}) {
  if (rule?.packagedOnly && product.isKilogram) return false;
  const rawNames = productCatalogNames(product);
  const names = rawNames.map(catalogText);
  const combined = names.join(' ');
  if (excluded.some(pattern => pattern.test(combined)) || rule?.exclude.test(combined)) return false;
  if (rule?.qualifier && !names.some(name => rule.qualifier.test(name))) return false;
  if (fat && !rawNames.flatMap(fatLabels).some(value => similarFat ? value !== fat && value >= 18 && value <= 23 : value === fat)) return false;
  // Use the same title that the shopper will see for the positive match.
  // A different translation may still expose a conflicting product type above.
  const title = rawNames[0];
  if (!title) return false;
  if (rule) {
    const identity = catalogProductIdentity(title, terms);
    if (rule.terms?.some(term => !identity.some(word => catalogWordStem(word) === term))) return false;
    return rule.match.test(identity.join(' '));
  }
  return matchesProductIdentity(title, terms);
}

function storeMinimum(product) {
  return product.isKilogram ? Number(product.minimumWeight) || 100 : 1;
}
function storeStep(product) {
  return product.isKilogram ? Number(product.weightStep) || 50 : 1;
}
function roundPurchaseQuantity(product, wanted) {
  const minimum = storeMinimum(product);
  const step = storeStep(product);
  return minimum + Math.ceil(Math.max(0, wanted - minimum) / step - 1e-9) * step;
}
function storeMeasure(unit, amount) {
  const name = catalogText(unit);
  if (/^(?:уп|упак|упаковка|упаковки|упаковок|пачка|пачки|пачек)$/u.test(name)) return {type:'pack', amount};
  if (/^(?:кг|kg|կգ|килограмм[а-я]*)$/u.test(name)) return {type:'weight', amount:amount * 1000};
  if (/^(?:г|гр|g|գ|գր|грамм[а-я]*)$/u.test(name)) return {type:'weight', amount};
  if (/^(?:л|l|լ|литр[а-я]*)$/u.test(name)) return {type:'volume', amount:amount * 1000};
  if (/^(?:мл|ml|մլ|миллилитр[а-я]*)$/u.test(name)) return {type:'volume', amount};
  if (name === 'ст л' || name === 'ч л') return {type:'spoon', amount:amount * (name === 'ст л' ? 15 : 5)};
  if (/^(?:зубч|зубчик[а-я]*)$/u.test(name)) return {type:'weight', amount:amount * 4};
  if (/^(?:шт|штук[а-я]*|pcs?|pieces?|eggs?|հատ|հտ|пуч[а-я]*|bunch(?:es)?)$/u.test(name)) return {type:'count', amount};
  return null;
}
function storePackSize(product, type) {
  const units = 'миллилитр[а-я]*|килограмм[а-я]*|грамм[а-я]*|литр[а-я]*|штук[а-я]*|pieces?|eggs?|կգ|գր|մլ|հատ|kg|ml|pcs?|кг|гр|мл|шт|[gгlлգլ]';
  const size = `(\\d+(?:[,.]\\d+)?)\\s*(${units})(?=[xх]\\s*\\d|[^\\p{L}]|$)`;
  const pattern = new RegExp(`(?<![\\d\\p{L}])(?:(\\d+)\\s*[xх×*]\\s*)?${size}(?:\\.?\\s*[xх×*]\\s*(\\d+))?`, 'giu');
  for (const name of productCatalogNames(product)) {
    for (const [, before, value, unit, after] of name.normalize('NFKC').matchAll(pattern)) {
      const measure = storeMeasure(unit, Number(value.replace(',', '.')) * Number(before || after || 1));
      if (measure?.type === type && measure.amount > 0) return measure.amount;
    }
  }
  return null;
}
function storePurchaseFor(product, wanted, rule) {
  const gramsPerPiece = rule?.gramsPerPiece;
  if (wanted?.type === 'spoon') {
    const powder = productCatalogNames(product).some(name => /(?:^| )(?:перец|соль|сахар)(?= |$)|black pepper|salt|sugar/u.test(catalogText(name)));
    const multiplier = productCatalogNames(product).some(name => /перец|pepper/u.test(catalogText(name))) ? 0.46 : 1;
    wanted = {type:powder ? 'weight' : 'volume',amount:wanted.amount*multiplier};
  }
  if (!wanted) return {quantity:storeMinimum(product), known:true};
  const estimatedWeight = wanted.type === 'count' && gramsPerPiece ? wanted.amount * gramsPerPiece : null;
  if (product.isKilogram) {
    const weight = wanted.type === 'weight' || (wanted.type === 'volume' && rule?.liquidDairy) ? wanted.amount : estimatedWeight;
    return {
      quantity:weight === null ? storeMinimum(product) : roundPurchaseQuantity(product, weight),
      known:weight !== null,
      estimatedFromPieces:estimatedWeight !== null,
    };
  }
  const alternate = rule?.liquidDairy && ({volume:'weight', weight:'volume'})[wanted.type];
  const packSize = wanted.type === 'pack' ? null : storePackSize(product, wanted.type) || (alternate && storePackSize(product, alternate)) || null;
  const packWeight = !packSize && estimatedWeight !== null ? storePackSize(product, 'weight') : null;
  const singleSize = wanted.type === 'weight' && productCatalogNames(product).some(name =>
    /(?:^| )(?:pc|шт|հատ|հտ|пучок|bunch)$/u.test(catalogText(name))) ? gramsPerPiece : null;
  const ratio = wanted.type === 'pack' ? wanted.amount
    : packSize ? wanted.amount / packSize : packWeight ? estimatedWeight / packWeight
    : singleSize ? wanted.amount / singleSize : wanted.type === 'count' && wanted.amount <= 1 ? wanted.amount : null;
  const requiredPacks = ratio ?? 1;
  return {
    quantity:roundPurchaseQuantity(product, requiredPacks),
    known:ratio !== null,
    estimatedFromPieces:packWeight !== null,
  };
}
function storePurchaseCost(product, quantity) {
  return Number(product.price) * (product.isKilogram ? quantity / 1000 : quantity);
}

function rankStoreProductsForIngredient(alternatives, products, wanted, allergies) {
  return products
    .flatMap(product => {
      if (!Number.isFinite(Number(product.price)) || Number(product.price) <= 0) return [];
      if (matchingAllergy(allergies, [...productCatalogNames(product), product.name])) return [];
      const criteria = alternatives.find(option => matchesStoreIngredient(product, option));
      if (!criteria) return [];
      const purchase = storePurchaseFor(product, wanted, criteria.rule);
      const purchaseCost = purchase.known ? storePurchaseCost(product, purchase.quantity) : null;
      return [{...product, purchaseQuantity:purchase.quantity, knownQuantity:purchase.known,
        estimatedFromPieces:purchase.estimatedFromPieces, purchaseCost, substitute:criteria.similarFat === true}];
    })
    .sort((a, b) => Number(b.knownQuantity) - Number(a.knownQuantity)
      || storePurchaseCost(a, a.purchaseQuantity) - storePurchaseCost(b, b.purchaseQuantity));
}

function prepareStoreLookup(item, recipeTitle, scale, allergies) {
  const alternatives = storeSearchAlternatives(item, recipeTitle);
  const blocked = Boolean(matchingAllergy(allergies, [item.name]));
  const queries = blocked ? [] : [...new Set(alternatives.flatMap(option => option.queries))];
  const wanted = storeMeasure(item.unit, item.amount * scale);
  const sauce = /паста|спагетти|пенне|фузилли|соус|суп|рагу/u.test(catalogText(recipeTitle));
  const similar = sauce && alternatives.length === 1 && alternatives[0].rule?.cookingCream && alternatives[0].fat === 20
    ? [{...alternatives[0], similarFat:true}] : [];
  const rank = (options, products, isAvailable) =>
    rankStoreProductsForIngredient(options, products, wanted, allergies).filter(product => {
      const available = product.isKilogram ? product.stockDetails?.availableWeight : product.stockDetails?.availableCount;
      return product.isMissing !== true && (available == null || Number(available) >= product.purchaseQuantity)
        && isAvailable(product);
    });
  return {
    queries,
    pageLimit:alternatives.some(option => option.fat || option.rule?.liquidDairy) ? 5 : 3,
    hint: blocked ? 'В ингредиенте есть совпадение с аллергией в настройках.' : '',
    rank(products, isAvailable = () => true) {
      return blocked ? [] : rank(alternatives, products, isAvailable);
    },
    substitutes(products, isAvailable = () => true) {
      return blocked ? [] : rank(similar, products, product => {
        const quantity = product.isKilogram ? product.stockDetails?.availableWeight : product.stockDetails?.availableCount;
        return quantity != null && isAvailable(product);
      });
    },
  };
}

async function findProductOptions(item, recipeTitle, scale, allergies, search, signal, isAvailable = () => true) {
  const lookup = prepareStoreLookup(item, recipeTitle, scale, allergies);
  const candidates = new Map();
  let searchError;
  let scannedAll = true;
  const searchedQueries = [];
  for (const query of lookup.queries) {
    for (let page = 1; page <= lookup.pageLimit && !signal.aborted; page += 1) {
      try {
        const result = await search(query, page);
        if (!Array.isArray(result?.products)) throw new Error('Каталог вернул некорректный список товаров.');
        if (!searchedQueries.includes(query)) searchedQueries.push(query);
        for (const product of result.products) {
          if (product?.id != null) candidates.set(String(product.id), product);
        }
        if (!(Number(result.pageCount) > page)) break;
        if (page === lookup.pageLimit) scannedAll = false;
      } catch (error) {
        searchError = error.message;
        break;
      }
    }
    if (signal.aborted) break;
  }
  const found = [...candidates.values()];
  let matches = lookup.rank(found, isAvailable);
  if (!matches.length && scannedAll && !searchError && !signal.aborted) matches = lookup.substitutes(found, isAvailable);
  return [storeIngredientKey(item), matches.slice(0, 3), {
    queries:searchedQueries,
    catalogCount:candidates.size,
    matchCount:matches.length,
    error:searchError || '',
  }];
}

export {catalogText, storeIngredientKey, storeProductHint, storeMinimum, storeStep, roundPurchaseQuantity, storePurchaseCost, findProductOptions, prepareStoreLookup};
