import 'dart:io';
import 'package:flutter/widgets.dart';

/// موفّر صور الأدوية — يبحث محلياً أولاً في الملفات المحفوظة ثم في الحزمة المدمجة
abstract final class DrugImageResolver {
  static const Map<String, String> _bundledDrugs = {
    'panadol extra': 'assets/images/drugs/panadol_extra.jpg',
    'بانادول اكسترا': 'assets/images/drugs/panadol_extra.jpg',
    'بنادول اكسترا': 'assets/images/drugs/panadol_extra.jpg',
    'panadol': 'assets/images/drugs/panadol.jpg',
    'بانادول': 'assets/images/drugs/panadol.jpg',
    'بنادول': 'assets/images/drugs/panadol.jpg',
    'cataflam': 'assets/images/drugs/cataflam.jpg',
    'كتافلام': 'assets/images/drugs/cataflam.jpg',
    'augmentin': 'assets/images/drugs/augmentin.jpg',
    'أوجمنتين': 'assets/images/drugs/augmentin.jpg',
    'اوجمنتين': 'assets/images/drugs/augmentin.jpg',
    'concor': 'assets/images/drugs/concor.jpg',
    'كونكور': 'assets/images/drugs/concor.jpg',
    'glucophage': 'assets/images/drugs/glucophage.jpg',
    'جلوكوفاج': 'assets/images/drugs/glucophage.jpg',
    'c-retard': 'assets/images/drugs/c_retard.jpg',
    'c retard': 'assets/images/drugs/c_retard.jpg',
    'سي ريتارد': 'assets/images/drugs/c_retard.jpg',
    'prospan': 'assets/images/drugs/prospan.jpg',
    'بروسبان': 'assets/images/drugs/prospan.jpg',
    'antinal': 'assets/images/drugs/antinal.jpg',
    'أنتينال': 'assets/images/drugs/antinal.jpg',
    'انتينال': 'assets/images/drugs/antinal.jpg',
    'mebo': 'assets/images/drugs/mebo.jpg',
    'ميبو': 'assets/images/drugs/mebo.jpg',
    'congestal': 'assets/images/drugs/congestal.jpg',
    'كونجستال': 'assets/images/drugs/congestal.jpg',
    '1 2 3': 'assets/images/drugs/1_2_3.jpg',
    '123': 'assets/images/drugs/1_2_3.jpg',
    'وان تو ثري': 'assets/images/drugs/1_2_3.jpg',
    'flurest': 'assets/images/drugs/flurest.jpg',
    'فلورست': 'assets/images/drugs/flurest.jpg',
    'ketofan': 'assets/images/drugs/ketofan.jpg',
    'كيتوفان': 'assets/images/drugs/ketofan.jpg',
    'voltaren': 'assets/images/drugs/voltaren.jpg',
    'فولتارين': 'assets/images/drugs/voltaren.jpg',
    'alphintern': 'assets/images/drugs/alphintern.jpg',
    'ألفينترن': 'assets/images/drugs/alphintern.jpg',
    'الفينترن': 'assets/images/drugs/alphintern.jpg',
    'ambezim': 'assets/images/drugs/ambezim.jpg',
    'أمبيزيم': 'assets/images/drugs/ambezim.jpg',
    'امبيزيم': 'assets/images/drugs/ambezim.jpg',
    'flagyl': 'assets/images/drugs/flagyl.jpg',
    'فلاجيل': 'assets/images/drugs/flagyl.jpg',
    'zyrtec': 'assets/images/drugs/zyrtec.jpg',
    'زيرتك': 'assets/images/drugs/zyrtec.jpg',
    'telfast': 'assets/images/drugs/telfast.jpg',
    'تلفاست': 'assets/images/drugs/telfast.jpg',
    'hibiotic': 'assets/images/drugs/hibiotic.jpg',
    'هاي بيوتك': 'assets/images/drugs/hibiotic.jpg',
    'curam': 'assets/images/drugs/curam.jpg',
    'كيرام': 'assets/images/drugs/curam.jpg',
    'omez': 'assets/images/drugs/omez.jpg',
    'أوميز': 'assets/images/drugs/omez.jpg',
    'اوميز': 'assets/images/drugs/omez.jpg',
    'controloc': 'assets/images/drugs/controloc.jpg',
    'كونترولوك': 'assets/images/drugs/controloc.jpg',
    'nexium': 'assets/images/drugs/nexium.jpg',
    'نيكسيوم': 'assets/images/drugs/nexium.jpg',
    'gaviscon': 'assets/images/drugs/gaviscon.jpg',
    'جافيسكون': 'assets/images/drugs/gaviscon.jpg',
    'motilium': 'assets/images/drugs/motilium.jpg',
    'موتيليوم': 'assets/images/drugs/motilium.jpg',
    'primperan': 'assets/images/drugs/primperan.jpg',
    'بريمبران': 'assets/images/drugs/primperan.jpg',
    'milga': 'assets/images/drugs/milga.jpg',
    'ميلجا': 'assets/images/drugs/milga.jpg',
    'neurobion': 'assets/images/drugs/neurobion.jpg',
    'نيوروبيون': 'assets/images/drugs/neurobion.jpg',
    'ferrotron': 'assets/images/drugs/ferrotron.jpg',
    'فيروترون': 'assets/images/drugs/ferrotron.jpg',
    'osteocare': 'assets/images/drugs/osteocare.jpg',
    'أوستيوكير': 'assets/images/drugs/osteocare.jpg',
    'اوستيوكير': 'assets/images/drugs/osteocare.jpg',
    'otrivin': 'assets/images/drugs/otrivin.jpg',
    'أوترفين': 'assets/images/drugs/otrivin.jpg',
    'اوترفين': 'assets/images/drugs/otrivin.jpg',
    'terramycin': 'assets/images/drugs/terramycin.jpg',
    'تيراميسين': 'assets/images/drugs/terramycin.jpg',
    'fucidin': 'assets/images/drugs/fucidin.jpg',
    'فيوسيدين': 'assets/images/drugs/fucidin.jpg',
    'kenacomb': 'assets/images/drugs/kenacomb.jpg',
    'كيناكومب': 'assets/images/drugs/kenacomb.jpg',
    'betadine': 'assets/images/drugs/betadine.jpg',
    'بيتادين': 'assets/images/drugs/betadine.jpg',
    'strepsils': 'assets/images/drugs/strepsils.jpg',
    'ستربسلز': 'assets/images/drugs/strepsils.jpg',
  };

  /// استرجاع موفر الصورة إما من ملف محلي أو حزمة الأصول المدمجة
  static ImageProvider? resolveImage({String? imagePath, String? productName}) {
    // 1) ملف محلي محفوظ على الجهاز
    if (imagePath != null && imagePath.trim().isNotEmpty) {
      final file = File(imagePath.trim());
      if (file.existsSync()) {
        return FileImage(file);
      }
    }

    // 2) مطابقة الأصول المدمجة مع التطبيق أوفلاين
    if (productName != null && productName.trim().isNotEmpty) {
      final name = productName.trim().toLowerCase();
      for (final entry in _bundledDrugs.entries) {
        if (name.contains(entry.key.toLowerCase())) {
          return AssetImage(entry.value);
        }
      }
    }

    return null;
  }
}
