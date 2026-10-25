import json, os, re

AR = "مسكنات وخافض حرارة"
AB = "مضادات حيوية"
CV = "أدوية القلب والضغط"
DB = "أدوية السكر"
VT = "فيتامينات ومكملات غذائية"
CD = "أدوية البرد والكحة"
GI = "أدوية الجهاز الهضمي"
DR = "أدوية جلدية"
PD = "أدوية الأطفال"
MS = "مستلزمات طبية"
BC = "مستحضرات تجميل وعناية"
EY = "قطرة العين والأذن"
UR = "أدوية المسالك البولية"
HR = "أدوية الغدة والهرمونات"

DATA = """
بنادول|Panadol|AR|أقراص|Paracetamol 500 mg
بنادول إكسترا|Panadol Extra|AR|أقراص|Paracetamol 500 mg + Caffeine 65 mg
بنادول جوينت|Panadol Joint|AR|أقراص|Paracetamol 665 mg
بنادول كولد اند فلو|Panadol Cold & Flu|AR|أقراص|Paracetamol + Pseudoephedrine + Chlorpheniramine
بنادول نايت|Panadol Night|AR|أقراص|Paracetamol 500 mg + Diphenhydramine 25 mg
بنادول شراب|Panadol Syrup|PD|شراب|Paracetamol 120 mg/5 ml
بنادول لبوس|Panadol Suppositories|PD|لبوس|Paracetamol 125/250 mg
أدول|Adol|AR|أقراص|Paracetamol 500 mg
أدول إكسترا|Adol Extra|AR|أقراص|Paracetamol 500 mg + Caffeine 65 mg
أدول شراب|Adol Syrup|PD|شراب|Paracetamol 120 mg/5 ml
سيتال|Cetal|AR|أقراص|Paracetamol 500 mg
سيتال شراب|Cetal Syrup|PD|شراب|Paracetamol 120 mg/5 ml
سيتال لبوس|Cetal Suppositories|PD|لبوس|Paracetamol 125/250 mg
بروفين|Brufen|AR|أقراص|Ibuprofen 400/600 mg
بروفين شراب|Brufen Syrup|PD|شراب|Ibuprofen 100 mg/5 ml
كاتافلام|Cataflam|AR|أقراص|Diclofenac potassium 50 mg
فولتارين|Voltaren|AR|أقراص|Diclofenac sodium 50 mg
فولتارين إمولجيل|Voltaren Emulgel|AR|جيل|Diclofenac diethylamine 1%
دكلوفين|Declophen|AR|أقراص|Diclofenac sodium 50 mg
كيتوفان|Ketofan|AR|أقراص|Ketoprofen 50/100 mg
فيلدين|Feldene|AR|كبسولات|Piroxicam 20 mg
موبي فليكس? |skip
أوجمنتين|Augmentin|AB|أقراص|Amoxicillin 500 mg + Clavulanic acid 125 mg
أوجمنتين 1 جم|Augmentin 1 g|AB|أقراص|Amoxicillin 875 mg + Clavulanic acid 125 mg
أوجمنتين شراب|Augmentin Suspension|PD|معلق|Amoxicillin + Clavulanic acid
هيبيوتيك|Hibiotic|AB|أقراص|Amoxicillin 500 mg + Clavulanic acid 125 mg
كورام|Curam|AB|أقراص|Amoxicillin + Clavulanic acid
أموكسيل|Amoxil|AB|كبسولات|Amoxicillin 500 mg
إي موكس|E-Mox|AB|كبسولات|Amoxicillin 500 mg
زيثروماكس|Zithromax|AB|أقراص|Azithromycin 500 mg
أزروليد|Azrolid|AB|أقراص|Azithromycin 500 mg
كلاسيد|Klacid|AB|أقراص|Clarithromycin 500 mg
سيبرو|Cipro|AB|أقراص|Ciprofloxacin 500 mg
تافانيك|Tavanic|AB|أقراص|Levofloxacin 500 mg
فلاجيل|Flagyl|AB|أقراص|Metronidazole 500 mg
فلاجيل شراب|Flagyl Suspension|PD|معلق|Metronidazole 125 mg/5 ml
فاسيجين|Fasigyn|AB|أقراص|Tinidazole 500 mg
دالاسين سي|Dalacin C|AB|كبسولات|Clindamycin 300 mg
فيبراميسين|Vibramycin|AB|كبسولات|Doxycycline 100 mg
دوكسي|Doxy|AB|كبسولات|Doxycycline 100 mg
إريثروسين|Erythrocin|AB|أقراص|Erythromycin 500 mg
يوناسين|Unasyn|AB|فيال|Ampicillin + Sulbactam
روسيفين|Rocephin|AB|فيال|Ceftriaxone 1 g
سيفوتاكس|Cefotax|AB|فيال|Cefotaxime 1 g
زيناسيف|Zinacef|AB|فيال|Cefuroxime 750 mg
سبتازول|Septazole|AB|أقراص|Co-trimoxazole 480 mg
ديفلوكان|Diflucan|AB|كبسولات|Fluconazole 150 mg
فنجيكان|Fungican|AB|كبسولات|Fluconazole 150 mg
نيستاتين|Nystatin|AB|قطرة|Nystatin 100,000 IU/ml
كونكور|Concor|CV|أقراص|Bisoprolol 5 mg
كونكور كور|Concor Cor|CV|أقراص|Bisoprolol 2.5 mg
تينورمين|Tenormin|CV|أقراص|Atenolol 50 mg
كابوتين|Capoten|CV|أقراص|Captopril 25 mg
رينيتيك|Renitec|CV|أقراص|Enalapril 5/10 mg
زيستريل|Zestril|CV|أقراص|Lisinopril 10 mg
كوزار|Cozaar|CV|أقراص|Losartan 50 mg
ميكارديس|Micardis|CV|أقراص|Telmisartan 40/80 mg
ديوفان|Diovan|CV|أقراص|Valsartan 80 mg
نورفاسك|Norvasc|CV|أقراص|Amlodipine 5/10 mg
ألدوميت|Aldomet|CV|أقراص|Methyldopa 250 mg
لازيكس|Lasix|CV|أقراص|Furosemide 40 mg
ألدكتون|Aldactone|CV|أقراص|Spironolactone 25 mg
بلافيكس|Plavix|CV|أقراص|Clopidogrel 75 mg
ليبيتور|Lipitor|CV|أقراص|Atorvastatin 20 mg
كريستور|Crestor|CV|أقراص|Rosuvastatin 10 mg
زوكور|Zocor|CV|أقراص|Simvastatin 20 mg
نيترومنت|Nitromint|CV|بخاخ|Nitroglycerin spray
إيزوكيت|Isoket|CV|أقراص|Isosorbide dinitrate 10 mg
ديجوكسين|Digoxin|CV|أقراص|Digoxin 0.25 mg
كوردارون|Cordarone|CV|أقراص|Amiodarone 200 mg
إليكويس|Eliquis|CV|أقراص|Apixaban 5 mg
زاريلتو|Xarelto|CV|أقراص|Rivaroxaban 20 mg
كلكسين|Clexane|CV|حقن|Enoxaparin 40 mg
أسبرين بروتكت|Aspirin Protect|CV|أقراص|Acetylsalicylic acid 100 mg
جلوكوفاج|Glucophage|DB|أقراص|Metformin 500/850 mg
جلوكوفاج إكس آر|Glucophage XR|DB|أقراص|Metformin 500 mg extended release
دياميكرون|Diamicron|DB|أقراص|Gliclazide 80 mg
دياميكرون إم آر|Diamicron MR|DB|أقراص|Gliclazide 30 mg
أمريل|Amaryl|DB|أقراص|Glimepiride 2 mg
داونيل|Daonil|DB|أقراص|Glibenclamide 5 mg
جانوفيا|Januvia|DB|أقراص|Sitagliptin 100 mg
جالفوس|Galvus|DB|أقراص|Vildagliptin 50 mg
جارديانس|Jardiance|DB|أقراص|Empagliflozin 10/25 mg
فورسيجا|Forxiga|DB|أقراص|Dapagliflozin 10 mg
لانتوس|Lantus|DB|حقن|Insulin glargine 100 IU/ml
ميكستارد|Mixtard 30|DB|حقن|Insulin human 30/70
نوفورابيد|NovoRapid|DB|حقن|Insulin aspart
أكتارابيد|Actrapid|DB|حقن|Insulin human
تريسيبا|Tresiba|DB|حقن|Insulin degludec
أوزيمبيك|Ozempic|DB|حقن|Semaglutide
ريبيلسوس|Rybelsus|DB|أقراص|Semaglutide 3/7/14 mg
سنتروم|Centrum|VT|أقراص|Multivitamins + minerals
سوبرادين|Supradyn|VT|أقراص|Multivitamins + minerals
نيوروبيون|Neurobion|VT|أقراص|Vitamin B1 + B6 + B12
نيوروتون|Neuroton|VT|أقراص|Vitamin B complex
سي ريتارد|C-Retard|VT|أقراص|Vitamin C 500 mg sustained release
ديفارول|Devarol|VT|أمبول|Vitamin D3 200,000 IU
فيدروب|Vidrop|PD|قطرة|Vitamin D3 2800 IU/ml
كالسيد|Calcid|VT|أقراص|Calcium + Vitamin D3
هيموفر|Hemofer|VT|أقراص|Ferrous fumarate + folic acid
فوليك أسيد|Folic Acid|VT|أقراص|Folic acid 5 mg
أوماكور|Omacor|VT|كبسولات|Omega-3 fatty acids
أوميجا 3|Omega 3|VT|كبسولات|Fish oil
إنشور|Ensure|VT|بودرة|Nutritional supplement
بيدياسور|Pediasure|PD|بودرة|Nutritional supplement for children
فيتامين سي|Vitamin C|VT|أقراص|Ascorbic acid 500 mg
فيتامين د|Vitamin D|VT|كبسولات|Cholecalciferol 5000 IU
بي كومبلكس|Vitamin B Complex|VT|أقراص|B vitamins
حديد|Iron|VT|كبسولات|Ferrous sulfate
زنك|Zinc|VT|أقراص|Zinc 50 mg
ماغنسيوم|Magnesium|VT|أقراص|Magnesium 500 mg
كونجستال|Congestal|CD|أقراص|Paracetamol + Pseudoephedrine + Chlorpheniramine
كونجستال شراب|Congestal Syrup|PD|شراب|Paracetamol + Pseudoephedrine + Chlorpheniramine
كومتريكس|Comtrex|CD|أقراص|Paracetamol + Pseudoephedrine + Chlorpheniramine
كولدركس|Coldrex|CD|أكياس|Paracetamol + Phenylephrine + Vitamin C
راينوبرونت|Rhinopront|CD|كبسولات|Carbinoxamine + Pseudoephedrine
توسيفان|Tussivan|CD|شراب|Cough suppressant
توسيكولد|Tussicold|CD|شراب|Chlorpheniramine + Pseudoephedrine
بروسبان|Prospan|CD|شراب|Ivy leaf extract
ميوكوسولفان|Mucosolvan|CD|شراب|Ambroxol 30 mg/5 ml
بيسولفون|Bisolvon|CD|أقراص|Bromhexine 8 mg
فنتولين|Ventolin|CD|بخاخ|Salbutamol 100 mcg
فنتولين إكس|Ventolin Expectorant|CD|شراب|Salbutamol + Guaifenesin
سيريتايد|Seretide|CD|بخاخ|Fluticasone + Salmeterol
سيمبيكورت|Symbicort|CD|بخاخ|Budesonide + Formoterol
فليكسوتايد|Flixotide|CD|بخاخ|Fluticasone propionate
أتروفنت|Atrovent|CD|بخاخ|Ipratropium bromide
زيرتك|Zyrtec|CD|أقراص|Cetirizine 10 mg
زيرتك قطرة|Zyrtec Drops|PD|قطرة|Cetirizine 10 mg/ml
كلاريتين|Claritin|CD|أقراص|Loratadine 10 mg
تلفاست|Telfast|CD|أقراص|Fexofenadine 120/180 mg
أليجرا|Allegra|CD|أقراص|Fexofenadine 120 mg
زيزال|Xyzal|CD|أقراص|Levocetirizine 5 mg
أفيل|Avil|CD|أمبول|Pheniramine
تافيجيل|Tavegyl|CD|أقراص|Clemastine 1 mg
بولارامين|Polaramine|CD|أقراص|Dexchlorpheniramine 2 mg
أوتروفين|Otrivin|CD|بخاخ|Xylometazoline
نازونيكس|Nasonex|CD|بخاخ|Mometasone furoate
أفاميس|Avamys|CD|بخاخ|Fluticasone furoate
نيكسيوم|Nexium|GI|أقراص|Esomeprazole 40 mg
لوزيك|Losec|GI|كبسولات|Omeprazole 20 mg
أنتوبرال|Antopral|GI|كبسولات|Omeprazole 20 mg
كونترولوك|Controloc|GI|أقراص|Pantoprazole 40 mg
موتيليوم|Motilium|GI|أقراص|Domperidone 10 mg
بريمبران|Primperan|GI|أقراص|Metoclopramide 10 mg
بوسكوبان|Buscopan|GI|أقراص|Hyoscine butylbromide 10 mg
دوسباتالين|Duspatalin|GI|كبسولات|Mebeverine 200 mg
كولونا|Colona|GI|كبسولات|
جافيسكون|Gaviscon|GI|شراب|Sodium alginate + antacid
مالوكس|Maalox|GI|شراب|Aluminium + magnesium hydroxide
أنتينال|Antinal|GI|كبسولات|Nifuroxazide 200 mg
أنتينال شراب|Antinal Suspension|PD|معلق|Nifuroxazide 220 mg/5 ml
فورلاكس|Forlax|GI|أكياس|Macrogol 4000
دوفالاك|Duphalac|GI|شراب|Lactulose
دافلون|Daflon|GI|أقراص|Diosmin 450 mg + Hesperidin 50 mg
ليجالون|Legalon|GI|كبسولات|Silymarin 140 mg
كريون|Creon|GI|كبسولات|Pancreatin
سماكتا|Smecta|GI|أكياس|Diosmectite
بيديالايت|Pedialyte|PD|محلول|Oral rehydration solution
ماء غريب|Gripe Water|PD|شراب|Herbal (dill oil)
بروبيوتيك|Probiotic|GI|كبسولات|Lactobacillus
إنتروجيرمينا|Enterogermina|GI|أمبول|Bacillus clausii spores
بيتنوفيت|Betnovate|DR|كريم|Betamethasone valerate 0.1%
إيلوكون|Elocon|DR|كريم|Mometasone furoate 0.1%
ديرموفيت|Dermovate|DR|كريم|Clobetasol propionate 0.05%
فيوسيدين|Fucidin|DR|كريم|Fusidic acid 2%
باكتروبان|Bactroban|DR|مرهم|Mupirocin 2%
جاراميسين|Garamycin|DR|كريم|Gentamicin 0.1%
بيتادين|Betadine|DR|غسول|Povidone iodine 10%
كيناكومب|Kenacomb|DR|كريم|Triamcinolone + Neomycin + Nystatin + Gramicidin
كانستين|Canesten|DR|كريم|Clotrimazole 1%
لاميزيل|Lamisil|DR|كريم|Terbinafine 1%
فنجورال|Fungoral|DR|كريم|Ketoconazole 2%
أكنيروكسيد|Akneroxid|DR|جيل|Benzoyl peroxide 5/10%
ديفرين|Differin|DR|كريم|Adapalene 0.1%
روأكيوتان|Roaccutane|DR|كبسولات|Isotretinoin 20 mg
كالامين|Calamine|DR|لوشن|Calamine + zinc oxide
هيدروكورتيزون|Hydrocortisone|DR|كريم|Hydrocortisone 1%
زينك أوكسيد|Zinc Oxide|DR|مرهم|Zinc oxide 10%
ريفريش تيرز|Refresh Tears|EY|قطرة|Carboxymethylcellulose sodium 0.5%
سيستان|Systane|EY|قطرة|Polyethylene glycol + propylene glycol
توبراديكس|Tobradex|EY|قطرة|Tobramycin + Dexamethasone
ماكسيتول|Maxitrol|EY|قطرة|Neomycin + Polymyxin B + Dexamethasone
سيبروسين|Ciprocin|EY|قطرة|Ciprofloxacin 0.3%
أوتوسبورين|Otosporin|EY|قطرة|Hydrocortisone + Neomycin + Polymyxin B
سيروم ملح|Saline Nasal Spray|EY|بخاخ|Sodium chloride 0.9%
سرنجة 3 سم|Syringe 3 ml|MS|قطعة|Disposable syringe
سرنجة 5 سم|Syringe 5 ml|MS|قطعة|Disposable syringe
سرنجة أنسولين|Insulin Syringe|MS|قطعة|Disposable insulin syringe
شاش طبي|Gauze|MS|عبوة|Sterile gauze
قطن طبي|Cotton Wool|MS|عبوة|Absorbent cotton
لاصق طبي|Surgical Tape|MS|قطعة|Adhesive tape
كحول|Alcohol Swabs|MS|عبوة|Isopropyl alcohol 70%
قفازات|Examination Gloves|MS|عبوة|Latex / Nitrile
كمامة|Face Mask|MS|عبوة|3-ply surgical mask
ترمومتر|Thermometer|MS|قطعة|Digital thermometer
جهاز ضغط|Blood Pressure Monitor|MS|قطعة|Digital automatic monitor
جهاز سكر|Glucometer|MS|قطعة|Blood glucose meter
شرائط أكيوتشيك|Accu-Chek Strips|MS|عبوة|Glucose test strips
شرائط كونتور|Contour Plus Strips|MS|عبوة|Glucose test strips
نيبولايزر|Nebulizer|MS|قطعة|Compressor nebulizer
رباط ضاغط|Bandage|MS|قطعة|Elastic bandage
محلول ملح|Normal Saline|MS|زجاجة|Sodium chloride 0.9%
سيتافيل غسول|Cetaphil Cleanser|BC|غسول|Gentle skin cleanser
سيتافيل مرطب|Cetaphil Moisturizer|BC|كريم|Moisturizing cream
لاروش بوزيه|La Roche-Posay|BC|كريم|Dermatological skincare
يوسيرين|Eucerin|BC|كريم|Moisturizing cream
فازلين|Vaseline|BC|مرهم|Petroleum jelly
نيفيا|Nivea|BC|كريم|Moisturizing cream
جونسون بيبي|Johnson's Baby|BC|لوشن|Baby lotion
شامبو أطفال|Baby Shampoo|BC|زجاجة|No-tears shampoo
سينسوداين|Sensodyne|BC|زجاجة|Toothpaste for sensitive teeth
ليسترين|Listerine|BC|زجاجة|Antiseptic mouthwash
ديتول|Dettol|BC|زجاجة|Antiseptic solution
صابون طبي|Medicated Soap|BC|قطعة|Antibacterial soap
واقي شمس|Sunscreen SPF 50|BC|كريم|Sunscreen
كريم يدين|Hand Cream|BC|أنبوب|Moisturizing cream
مزيل عرق|Antiperspirant|BC|قطعة|Roll-on
غسول مهبلي|Vaginal Wash|BC|زجاجة|Intimate wash
فوط صحية|Sanitary Pads|BC|عبوة|
حفاضات أطفال|Baby Diapers|BC|عبوة|
مناديل مبللة|Baby Wipes|BC|عبوة|Wet wipes
شامبو|Shampoo|BC|زجاجة|Hair shampoo
فرشاة أسنان|Toothbrush|BC|قطعة|Soft toothbrush
أعواد قطن|Cotton Buds|BC|عبوة|Cotton swabs
معجون أسنان|Toothpaste|BC|أنبوب|Fluoride toothpaste
غسول فم|Mouthwash|BC|زجاجة|Antiseptic mouthwash
بروفينال|Profinal|AR|أقراص|Ibuprofen 400 mg
أسبرسيد|Aspocid|AR|أقراص|Acetylsalicylic acid 75 mg
ريفو|Rivo|AR|أقراص|Acetylsalicylic acid 75 mg
بنادول أكتيفاست|Panadol Actifast|AR|أقراص|Paracetamol 500 mg + Sodium bicarbonate
كاتافاست|Catafast|AR|أقراص|Diclofenac potassium 50 mg
أولفين|Olfen|AR|أقراص|Diclofenac sodium 50 mg
كيتولاك|Ketolac|AR|أقراص|Ketorolac 10 mg
زالديار|Zaldiar|AR|أقراص|Tramadol 37.5 mg + Paracetamol 325 mg
ترامال|Tramal|AR|كبسولات|Tramadol 50 mg
ألتراسيت|Ultracet|AR|أقراص|Tramadol 37.5 mg + Paracetamol 325 mg
زينات|Zinnat|AB|أقراص|Cefuroxime axetil 250/500 mg
سوبراكس|Suprax|AB|أقراص|Cefixime 400 mg
روليد|Rulide|AB|أقراص|Roxithromycin 150 mg
ميجاموكس|Megamox|AB|أقراص|Amoxicillin 500 mg + Clavulanic acid 125 mg
أمريزول|Amrizole|AB|أقراص|Metronidazole 500 mg
نيزورال|Nizoral|AB|أقراص|Ketoconazole 200 mg
سبورانوكس|Sporanox|AB|كبسولات|Itraconazole 100 mg
تريتاس|Tritace|CV|أقراص|Ramipril 5 mg
كو ديوفان|Co-Diovan|CV|أقراص|Valsartan 80 mg + Hydrochlorothiazide 12.5 mg
إكسفورج|Exforge|CV|أقراص|Amlodipine 5 mg + Valsartan 80 mg
بيتالوك|Betaloc|CV|أقراص|Metoprolol 50 mg
زيستوريتيك|Zestoretic|CV|أقراص|Lisinopril 20 mg + Hydrochlorothiazide 12.5 mg
موديوريتيك|Moduretic|CV|أقراص|Amiloride 5 mg + Hydrochlorothiazide 50 mg
ليبانثيل|Lipanthyl|CV|كبسولات|Fenofibrate 200 mg
برسنتين|Persantin|CV|أقراص|Dipyridamole 75 mg
جلوكوفانس|Glucovance|DB|أقراص|Metformin + Glibenclamide
جانوميت|Janumet|DB|أقراص|Sitagliptin 50 mg + Metformin 1000 mg
جالفوس ميت|Galvus Met|DB|أقراص|Vildagliptin 50 mg + Metformin 1000 mg
أكتوس|Actos|DB|أقراص|Pioglitazone 30 mg
نوفوميكس|NovoMix 30|DB|حقن|Insulin aspart 30/70
ليفيمير|Levemir|DB|حقن|Insulin detemir
كال دي فيتا|Cal-D-Vita|VT|أقراص|Calcium + Vitamin D3
نيوروبيون أمبول|Neurobion Ampoules|VT|أمبول|Vitamin B complex
فيروفول|Ferrofol|VT|كبسولات|Iron + folic acid
فيتاسيد سي|Vitacid C|VT|أقراص|Vitamin C 500 mg
فلوتاب|Flutab|CD|كبسولات|Paracetamol + Pseudoephedrine + Chlorpheniramine
ثيرافلو|Theraflu|CD|أكياس|Paracetamol + Pheniramine + Vitamin C
سينوبريت|Sinupret|CD|أقراص|Herbal nasal decongestant
إيليادين|Iliadin|CD|بخاخ|Oxymetazoline
أليرجيل|Allergyl|CD|أقراص|Chlorpheniramine 4 mg
إيريوس|Aerius|CD|أقراص|Desloratadine 5 mg
سينجولير|Singulair|CD|أقراص|Montelukast 10 mg
سبيريفا|Spiriva|CD|بخاخ|Tiotropium bromide
بيرودوال|Berodual|CD|بخاخ|Ipratropium + Fenoterol
إيموديوم|Imodium|GI|كبسولات|Loperamide 2 mg
سباسفون|Spasfon|GI|أقراص|Phloroglucinol 80 mg
أنتودين|Antodine|GI|أقراص|Famotidine 20 mg
دي نول|De-Nol|GI|أقراص|Bismuth subcitrate 120 mg
سينوكوت|Senokot|GI|أقراص|Senna extract
دلكولاكس|Dulcolax|GI|أقراص|Bisacodyl 5 mg
بروكتوسيديل|Proctosedyl|GI|مرهم|Hydrocortisone + Cinchocaine
أورسوفالك|Ursofalk|GI|كبسولات|Ursodeoxycholic acid 250 mg
تروسيد|Trosyd|DR|كريم|Tioconazole 1%
دكتارين|Daktarin|DR|كريم|Miconazole 2%
فيوكورت|Fucicort|DR|كريم|Fusidic acid + Hydrocortisone
موميت|Momate|DR|كريم|Mometasone furoate 0.1%
ديبروسون|Diprosone|DR|كريم|Betamethasone dipropionate 0.05%
نيزورال شامبو|Nizoral Shampoo|DR|زجاجة|Ketoconazole 2%
بنزاك|Benzac|DR|جيل|Benzoyl peroxide 5%
دالاسين تي|Dalacin T|DR|لوشن|Clindamycin 1%
زينيريت|Zineryt|DR|لوشن|Erythromycin + Zinc acetate
كونتراكتيوبكس|Contractubex|DR|جيل|Scar treatment gel
تيرز ناتشورال|Tears Naturale|EY|قطرة|Artificial tears
هايفريش|Hyfresh|EY|قطرة|Sodium hyaluronate 0.1%
بريد فورت|Pred Forte|EY|قطرة|Prednisolone acetate 1%
زايمار|Zymar|EY|قطرة|Gatifloxacin 0.3%
فيجاموكس|Vigamox|EY|قطرة|Moxifloxacin 0.5%
كوليكيد|Colicaid|PD|قطرة|Simethicone + dill oil
إنفاكول|Infacol|PD|قطرة|Simethicone
نان 1|Nan 1|PD|عبوة|Infant formula
سمايلاك|Similac|PD|عبوة|Infant formula
بيبيلاك|Bebelac|PD|عبوة|Infant formula
إبر وخز|Lancets|MS|عبوة|Blood glucose lancets
فياجرا|Viagra|UR|أقراص|Sildenafil 50 mg
سياليس|Cialis|UR|أقراص|Tadalafil 20 mg
ليفيترا|Levitra|UR|أقراص|Vardenafil 20 mg
بروسكار|Proscar|UR|أقراص|Finasteride 5 mg
زاترال|Xatral|UR|أقراص|Alfuzosin 10 mg
يوريسپاس|Urispas|UR|أقراص|Flavoxate 200 mg
سيستون|Cystone|UR|أقراص|Herbal urinary supplement
إيوثيروكس|Euthyrox|HR|أقراص|Levothyroxine 50/100 mcg
إلتروكسين|Eltroxin|HR|أقراص|Levothyroxine 100 mcg
هوستاكورتين|Hostacortin|HR|أقراص|Prednisolone 5 mg
سولوبريد|Solupred|HR|أقراص|Prednisolone 20 mg
ديكساترول|Dexatrol|HR|أمبول|Dexamethasone 8 mg
"""

CATS = {"AR": AR, "AB": AB, "CV": CV, "DB": DB, "VT": VT, "CD": CD,
        "GI": GI, "DR": DR, "PD": PD, "MS": MS, "BC": BC, "EY": EY,
        "UR": UR, "HR": HR}

rows = []
for line in DATA.strip().splitlines():
    line = line.strip()
    if not line or "|skip" in line:
        continue
    parts = [p.strip() for p in line.split("|")]
    if len(parts) != 5:
        raise SystemExit("bad line: " + line)
    ar, en, cat, form, active = parts
    rows.append({
        "ar": ar,
        "en": en,
        "category": CATS[cat],
        "form": form,
        "active": active,
    })

seen_ar, seen_en = set(), set()
for r in rows:
    if r["ar"] in seen_ar:
        raise SystemExit("duplicate ar: " + r["ar"])
    if r["en"].lower() in seen_en:
        raise SystemExit("duplicate en: " + r["en"])
    seen_ar.add(r["ar"])
    seen_en.add(r["en"].lower())

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
out = os.path.join(ROOT, "assets", "data", "drug_catalog.json")
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "w", encoding="utf-8", newline="\n") as f:
    json.dump(rows, f, ensure_ascii=False, indent=1)
    f.write("\n")
print("entries:", len(rows), "->", out, os.path.getsize(out), "bytes")
print("categories:", sorted({r["category"] for r in rows}))
