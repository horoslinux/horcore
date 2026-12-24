# Kurulum hata kodları

HorOS hata ekranı ilk başarısız aşamanın kodunu gösterir. Ayrıntılar canlı ortamda `/var/log/horos-install-result.log` ve `/var/log/archinstall/install.log` dosyalarındadır. Yeniden denemeden veya sistemi kapatmadan önce gerekli günlükleri kaydedin.

| Kod | Aşama |
| --- | --- |
| 10 | Kurulum yapılandırması oluşturulamadı |
| 11 | Paket hazırlığı başarısız |
| 12 | Hedef bağlamaları kapatılamadı |
| 13 | Mevcut bölüm hazırlanamadı |
| 14 | Seçilen boş alan veya EFI planı artık geçerli değil |
| 15 | Hedef disk bulunamadı veya kapasitesi değişti |
| 20 | Archinstall başarısız, özgün çıkış kodu sonuç günlüğünde |
| 21 | HorOS dosyaları uygulanamadı |
| 22 | Plasma Setup veya ilk kullanıcı servisleri hazırlanamadı |
| 23 | HorOS duvar kâğıdı veya Plasma duvar kâğıdı aracı eksik |
| 24 | Papirus-Dark veya Plasma ikon aracı eksik |
| 25 | Limon çevrimdışı sistem kurulumu başarısız |
| 31 | Kurulu HorOS kökü bulunamadı |
| 32 | Doğrulama için bölümler bağlanamadı |
| 33 | Çekirdek dosyası eksik |
| 34 | Initramfs dosyası eksik |
| 35 | Plasma Setup servisi eksik veya etkin değil |
| 36 | Önyükleyici dosyaları eksik |
| 37 | Diğer açılış doğrulama hataları |
| 99 | Kurulum için gerekli seçimler eksik |

Birden fazla sorun varsa ekranda ilk açılış kontrolü hatası görünür. Diğer doğrulama sonuçları sonuç günlüğünde yer alır. `Kabuk` seçeneğiyle günlükler okunabilir.
