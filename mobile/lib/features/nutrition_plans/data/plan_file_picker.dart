import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

enum PlanFileSource { camera, gallery, file }

typedef PickedFile = ({Uint8List bytes, String name});

abstract interface class PlanFilePicker {
  /// Null when the user cancels.
  Future<PickedFile?> pick(PlanFileSource source);
}

final planFilePickerProvider = Provider<PlanFilePicker>((_) => DevicePlanFilePicker());

class DevicePlanFilePicker implements PlanFilePicker {
  @override
  Future<PickedFile?> pick(PlanFileSource source) async {
    switch (source) {
      case PlanFileSource.camera:
      case PlanFileSource.gallery:
        // Downscaled JPEG keeps photos readable and under the 5 MB image limit.
        final x = await ImagePicker().pickImage(
          source: source == PlanFileSource.camera ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 2400,
          maxHeight: 2400,
          imageQuality: 85,
        );
        if (x == null) return null;
        return (bytes: await x.readAsBytes(), name: x.name);
      case PlanFileSource.file:
        final files = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
        );
        final f = files.firstOrNull;
        if (f == null) return null;
        return (bytes: await f.readAsBytes(), name: f.name);
    }
  }
}
