import 'dart:typed_data';

/// Web: no se comprime. Devuelve null para que se suban los bytes originales.
Future<Uint8List?> achicarVideo(String path,
        {void Function(double progreso)? onProgreso}) async =>
    null;
