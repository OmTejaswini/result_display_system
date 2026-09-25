class CameraFeed {
  final int id;
  final String ipAddress;
  final String controlUnitName;
  String currentImageUrl;
  DateTime lastUpdate;
  bool isOnline;
  int imageCount;

  CameraFeed({
    required this.id,
    required this.ipAddress,
    required this.controlUnitName,
    required this.currentImageUrl,
    required this.lastUpdate,
    this.isOnline = true,
    this.imageCount = 0,
  });

  CameraFeed copyWith({
    String? currentImageUrl,
    DateTime? lastUpdate,
    bool? isOnline,
    int? imageCount,
  }) {
    return CameraFeed(
      id: id,
      ipAddress: ipAddress,
      controlUnitName: controlUnitName,
      currentImageUrl: currentImageUrl ?? this.currentImageUrl,
      lastUpdate: lastUpdate ?? this.lastUpdate,
      isOnline: isOnline ?? this.isOnline,
      imageCount: imageCount ?? this.imageCount,
    );
  }
}