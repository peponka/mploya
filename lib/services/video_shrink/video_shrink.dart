// Achica un video antes de subirlo (1/12/2026).
//
// En el celular se recomprime a 960x540 con `video_compress`: un video de 60 s
// grabado con la cámara nativa (50-150 MB) queda en unos pocos MB, entra en el
// límite de 50 MB por archivo de Supabase y gasta mucho menos espacio y
// transferencia. En la web no hay compresor nativo: se sube tal cual (el
// navegador ya graba en WebM liviano).
export 'video_shrink_stub.dart'
    if (dart.library.io) 'video_shrink_native.dart';
