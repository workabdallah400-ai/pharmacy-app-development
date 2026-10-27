import json
import re

with open('tool/egyptian-drugs.json', encoding='utf-8') as f:
    raw_drugs = json.load(f)

print(f'Loaded {len(raw_drugs)} raw Egyptian drugs.')

def clean_text(s):
    if not s:
        return ''
    s = s.strip()
    s = re.sub(r'\s+', ' ', s)
    return s

def classify_category(cls, route, name_en, name_ar):
    text = f'{cls} {route} {name_en} {name_ar}'.upper()
    
    if any(k in text for k in ['ANTIBIOTIC', 'ANTIBACTERIAL', 'ANTIFUNGAL', 'ANTIVIRAL', 'CEPHALOSPORIN', 'PENICILLIN', 'MACROLIDE', 'QUINOLONE', 'SULFONAMIDE', 'ANTI-INFECTIVE', 'CLINDAMYCIN', 'AMOXICILLIN', 'AZITHROMYCIN', 'CIPROFLOXACIN', 'CEFTRIAXONE']):
        return 'مضادات حيوية'
        
    if any(k in text for k in ['ANALGESIC', 'NSAID', 'ANTI-INFLAMMATORY', 'ANTIPYRETIC', 'PAIN', 'PARACETAMOL', 'IBUPROFEN', 'KETOPROFEN', 'DICLOFENAC', 'CATAFLAM', 'VOLTAREN', 'BRUFEN', 'CELECOXIB', 'MELOXICAM', 'RHEUMATIC', 'OSTEOARTHRITIS']):
        return 'مسكنات وخافض حرارة'
        
    if any(k in text for k in ['COLD', 'COUGH', 'ANTIHISTAMINE', 'BRONCHO', 'DECONGESTANT', 'EXPECTORANT', 'ASTHMA', 'ALLERGY', 'PSEUDOEPHEDRINE', 'CETIRIZINE', 'LORATADINE', 'FEXOFENADINE', 'CONGESTAL', '1 2 3', 'FLUMOX', 'SINE-UP', 'MUCOLYTIC', 'SALBUTAMOL']):
        return 'أدوية البرد والكحة'
        
    if any(k in text for k in ['CARDIO', 'HYPERTENSION', 'ANTIHYPERTENSIVE', 'STATIN', 'BETA BLOCKER', 'ACE INHIBITOR', 'HEART', 'ANTICOAGULANT', 'ANTIPLATELET', 'CALCIUM CHANNEL', 'ANGIOTENSIN', 'ARRHYTHM', 'AMLODIPINE', 'BISOPROLOL', 'CONCOR', 'ATORVASTATIN', 'LIPITOR', 'CLOPIDOGREL', 'PLAVIX', 'ASPIRIN', 'LOSARTAN', 'VALSARTAN']):
        return 'أدوية القلب والضغط'
        
    if any(k in text for k in ['DIABETES', 'INSULIN', 'HYPOGLYCEMIC', 'METFORMIN', 'GLUCO', 'GLIMEPIRIDE', 'AMARYL', 'JANUVIA', 'GLICLAZIDE', 'DIAMICRON', 'FORXIGA', 'JARDIANCE']):
        return 'أدوية السكر'
        
    if any(k in text for k in ['VITAMIN', 'MINERAL', 'SUPPLEMENT', 'IRON', 'CALCIUM', 'ANTIOXIDANT', 'ZINC', 'FOLIC', 'OMEGA', 'FERRO', 'HAEM', 'BIOTIN', 'MAGNESIUM', 'MULTIVITAMIN']):
        return 'فيتامينات ومكملات غذائية'
        
    if any(k in text for k in ['ULCER', 'PROTON PUMP', 'GASTRO', 'ANTACID', 'LAXATIVE', 'ANTIDIARRHEAL', 'ANTISPASMODIC', 'COLON', 'DIGESTIVE', 'BOWEL', 'HEPAT', 'LIVER', 'OMEPRAZOLE', 'PANTOPRAZOLE', 'ESOMEPRAZOLE', 'NEXIUM', 'CONTROLOC', 'ANTINAL', 'LACTULOSE', 'COLONA', 'SPASMO', 'MOTILIUM', 'DOMPERIDONE', 'ANTIEMETIC']):
        return 'أدوية الجهاز الهضمي'
        
    if any(k in text for k in ['EYE', 'OPHTHALM', 'EAR', 'OTIC', 'CONJUNCTIV', 'TOBRADEX', 'TOBREX', 'CATARACT', 'GLAUCOMA', 'TEARS', 'VISINE', 'OTOCALM']):
        return 'قطرة العين والأذن'
        
    if any(k in text for k in ['UROLOG', 'URINARY', 'PROSTATE', 'ERECTILE', 'BLADDER', 'TAMSULOSIN', 'OMNIC', 'VIAGRA', 'SILDENAFIL', 'CIALIS', 'TADALAFIL', 'SEXUAL TONIC', 'KIDNEY', 'URIC']):
        return 'أدوية المسالك البولية'
        
    if any(k in text for k in ['THYROID', 'HORMONE', 'CONTRACEPTIVE', 'ESTROGEN', 'PROGESTERONE', 'CORTICOSTEROID', 'STEROID', 'OVULAT', 'ELTROXIN', 'EUTHYROX', 'DEXAMETHASONE', 'PREDNISOLONE']):
        return 'أدوية الغدة والهرمونات'
        
    if any(k in text for k in ['PSYCHIATRIC', 'ANTIDEPRESSANT', 'ANTIEPILEPTIC', 'EPILEPSY', 'GABA', 'CNS', 'NEURO', 'SEDATIVE', 'ANXIOLYTIC', 'PARKINSON', 'PREGABALIN', 'GABAPENTIN', 'LYRICA', 'CONVULSION']):
        return 'أدوية المخ والأعصاب'
        
    if any(k in text for k in ['ANTINEOPLASTIC', 'ONCOLOGY', 'CHEMOTHERAPY', 'IMMUNOSUPPRESSIVE', 'IMMUNO', 'TUMOR', 'CANCER']):
        return 'أدوية الأورام والمناعة'
        
    if any(k in text for k in ['PEDIATRIC', 'INFANT', 'BABY', 'CHILD']):
        return 'أدوية الأطفال'
        
    if any(k in text for k in ['SKIN', 'HAIR', 'DERMATOL', 'COSMETIC', 'SUN BLOCK', 'ACNE', 'SHAMPOO', 'CREAM', 'LOTION', 'MASSAGE', 'VAGINAL CARE', 'ORAL CARE', 'WHITENING', 'MOISTURIZ']):
        return 'مستحضرات تجميل وعناية'
        
    if any(k in text for k in ['ANTISEPTIC', 'DISINFECTANT', 'STERILE', 'SOLUTION', 'STRIP', 'SYRINGE', 'BANDAGE', 'GAUZE', 'COTTON']):
        return 'مستلزمات طبية'
        
    return 'أدوية أخرى'

def classify_form(route, name_en):
    r = (route or '').upper()
    n = (name_en or '').upper()
    
    if 'INJ' in r or 'INJECTION' in r:
        if 'VIAL' in n: return 'فيال'
        return 'أمبول'
        
    if 'SOLID' in r:
        if 'CAP' in n: return 'كبسولات'
        if 'EFF' in n or 'SACHET' in n: return 'أكياس'
        return 'أقراص'
        
    if 'LIQUID' in r or 'SYRUP' in n or 'SUSP' in n:
        return 'شراب'
        
    if 'TOPICAL' in r:
        if 'CREAM' in n: return 'كريم'
        if 'OINT' in n: return 'مرهم'
        if 'GEL' in n: return 'جيل'
        if 'LOTION' in n: return 'لوشن'
        return 'مرهم'
        
    if 'EYE' in r or 'EAR' in r or 'DROP' in n:
        if 'OINT' in n: return 'مرهم'
        return 'قطرة'
        
    if 'SPRAY' in r or 'SPRAY' in n:
        return 'بخاخ'
        
    if 'EFF' in r or 'SACHET' in n:
        return 'أكياس'
        
    if 'RECTAL' in r or 'VAGINAL' in r or 'SUPP' in n:
        return 'لبوس'
        
    if 'SOAP' in r or 'SOAP' in n:
        return 'قطعة'
        
    if 'CAP' in n: return 'كبسولات'
    if 'CREAM' in n: return 'كريم'
    if 'OINT' in n: return 'مرهم'
    if 'GEL' in n: return 'جيل'
    if 'VIAL' in n: return 'فيال'
    if 'AMP' in n: return 'أمبول'
    if 'SYRUP' in n or 'SUSP' in n: return 'شراب'
    if 'DROP' in n: return 'قطرة'
    if 'SPRAY' in n: return 'بخاخ'
    
    return 'أقراص'

catalog = []
seen_keys = set()

for d in raw_drugs:
    ar = clean_text(d.get('commercial_name_ar'))
    en = clean_text(d.get('commercial_name_en'))
    sci = clean_text(d.get('scientific_name'))
    mfr = clean_text(d.get('manufacturer'))
    cls = clean_text(d.get('drug_class'))
    route = clean_text(d.get('route'))
    
    if not ar and not en:
        continue
    if not ar:
        ar = en
    if not en:
        en = ar
        
    # Deduplication key based on normalized combination
    key = f'{ar}|{en}'.lower()
    if key in seen_keys:
        continue
    seen_keys.add(key)
    
    cat = classify_category(cls, route, en, ar)
    form = classify_form(route, en)
    
    item = {
        'ar': ar,
        'en': en,
        'category': cat,
        'form': form,
        'active': sci,
    }
    if mfr:
        item['mfr'] = mfr
        
    catalog.append(item)

print(f'Generated catalog with {len(catalog)} unique Egyptian medicines.')

out_path = 'assets/data/drug_catalog.json'
with open(out_path, 'w', encoding='utf-8') as f:
    json.dump(catalog, f, ensure_ascii=False, separators=(',', ':'))

import os
file_size_mb = os.path.getsize(out_path) / 1024 / 1024
print(f'Wrote to {out_path} ({file_size_mb:.2f} MB).')
