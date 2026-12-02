
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.initialize();
  runApp(const LamstFnApp());
}

// ==========================================
// ألوان التطبيق
// ==========================================

class AppColors {
  static const background = Color(0xFF0D1117);
  static const surface = Color(0xFF161B22);
  static const surface2 = Color(0xFF21262D);
  static const primary = Color(0xFF1F6FEB);
  static const blue = Color(0xFF58A6FF);
  static const text = Color(0xFFE6EDF3);
  static const muted = Color(0xFF8B949E);
  static const green = Color(0xFF2EA043);
  static const orange = Color(0xFFD29922);
  static const red = Color(0xFFCF222E);
}

// ==========================================
// بيانات المجلد
// ==========================================

class PostFolder {
  int id;
  String name;
  String description;
  List<String> images;
  DateTime? publishDate;
  bool published;

  PostFolder({
    required this.id,
    required this.name,
    this.description = '',
    List<String>? images,
    this.publishDate,
    this.published = false,
  }) : images = images ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'images': images,
        'publishDate': publishDate?.toIso8601String(),
        'published': published,
      };

  factory PostFolder.fromJson(Map<String, dynamic> json) {
    return PostFolder(
      id: json['id'],
      name: json['name'],
      description: json['description'] ?? '',
      images: List<String>.from(json['images'] ?? []),
      publishDate: json['publishDate'] == null
          ? null
          : DateTime.parse(json['publishDate']),
      published: json['published'] ?? false,
    );
  }
}

// ==========================================
// خدمة الإشعارات
// ==========================================

class NotificationService {
  static final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    tzdata.initializeTimeZones();

    // التوقيت المحلي لليمن (عدن وصنعاء UTC+3).
    tz.setLocalLocation(tz.getLocation('Asia/Aden'));

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');

    const settings = InitializationSettings(android: android);

    await plugin.initialize(settings);

    final androidPlugin = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.requestNotificationsPermission();
  }

  static Future<void> schedule(PostFolder folder) async {
    if (folder.publishDate == null) return;

    final date = folder.publishDate!;

    if (!date.isAfter(DateTime.now())) {
      await cancel(folder.id);
      return;
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'lamst_posts',
        'مواعيد المنشورات',
        channelDescription: 'تنبيهات مواعيد نشر الصور',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
      ),
    );

    await plugin.zonedSchedule(
      folder.id,
      'حان موعد النشر',
      'حان وقت نشر مجلد: ${folder.name}',
      tz.TZDateTime.from(date, tz.local),
      details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: folder.id.toString(),
    );
  }

  static Future<void> cancel(int id) async {
    await plugin.cancel(id);
  }
}

// ==========================================
// التطبيق
// ==========================================

class LamstFnApp extends StatelessWidget {
  const LamstFnApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'لمسة فن للمنشورات',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.primary,
          surface: AppColors.surface,
        ),
      ),
      home: const HomePage(),
    );
  }
}

// ==========================================
// الصفحة الرئيسية
// ==========================================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const storageKey = 'lamst_fn_folders';

  List<PostFolder> folders = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    loadFolders();
  }

  Future<void> loadFolders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = prefs.getString(storageKey);

      if (data != null) {
        final list = jsonDecode(data) as List;
        folders = list.map((e) => PostFolder.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint('Load error: $e');
    }

    if (mounted) {
      setState(() => loading = false);
    }
  }

  Future<void> saveFolders() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(
      storageKey,
      jsonEncode(folders.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> addFolder() async {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('إنشاء مجلد جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'اسم المجلد',
                hintText: 'مثلاً: ديكورات خشبية',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descriptionController,
              decoration: const InputDecoration(
                labelText: 'وصف المنشور',
                hintText: 'اكتب وصفاً للصور...',
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (nameController.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('إنشاء'),
          ),
        ],
      ),
    );

    if (result == true && nameController.text.trim().isNotEmpty) {
      final folder = PostFolder(
        id: DateTime.now().millisecondsSinceEpoch,
        name: nameController.text.trim(),
        description: descriptionController.text.trim(),
      );

      setState(() => folders.insert(0, folder));
      await saveFolders();

      if (mounted) {
        openFolder(folder);
      }
    }

    nameController.dispose();
    descriptionController.dispose();
  }

  Future<void> deleteFolder(PostFolder folder) async {
    await NotificationService.cancel(folder.id);

    for (final path in folder.images) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }

    final directory = await getApplicationDocumentsDirectory();
    final folderDirectory = Directory('${directory.path}/folder_${folder.id}');

    if (await folderDirectory.exists()) {
      await folderDirectory.delete(recursive: true);
    }

    setState(() => folders.removeWhere((f) => f.id == folder.id));
    await saveFolders();
  }

  void openFolder(PostFolder folder) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FolderPage(
          folder: folder,
          onChanged: saveFolders,
        ),
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheduled = folders
        .where((f) =>
            f.publishDate != null &&
            f.publishDate!.isAfter(DateTime.now()) &&
            !f.published)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'لمسة فن للمنشورات',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addFolder,
        icon: const Icon(Icons.create_new_folder),
        label: const Text('مجلد جديد'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1F6FEB), Color(0xFF0D419D)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.photo_library_rounded,
                        size: 45,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'إدارة منشوراتك',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text('عدد المجلدات: ${folders.length}'),
                            Text('مواعيد قادمة: $scheduled'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: folders.isEmpty
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.folder_open,
                                size: 75,
                                color: AppColors.muted,
                              ),
                              SizedBox(height: 12),
                              Text(
                                'لا توجد مجلدات حتى الآن',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                'اضغط على مجلد جديد للبدء',
                                style: TextStyle(color: AppColors.muted),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
                          itemCount: folders.length,
                          itemBuilder: (context, index) {
                            final folder = folders[index];

                            return Card(
                              color: AppColors.surface,
                              margin: const EdgeInsets.only(bottom: 12),
                              child: ListTile(
                                contentPadding: const EdgeInsets.all(12),
                                leading: folder.images.isNotEmpty
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Image.file(
                                          File(folder.images.first),
                                          width: 60,
                                          height: 60,
                                          fit: BoxFit.cover,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.folder,
                                        size: 45,
                                        color: AppColors.blue,
                                      ),
                                title: Text(
                                  folder.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  '${folder.images.length} صورة\n'
                                  '${folder.publishDate == null ? 'لم يتم تحديد موعد' : formatDate(folder.publishDate!)}',
                                ),
                                isThreeLine: true,
                                trailing: PopupMenuButton<String>(
                                  onSelected: (value) async {
                                    if (value == 'delete') {
                                      final confirm = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: const Text('حذف المجلد؟'),
                                          content: const Text(
                                            'سيتم حذف المجلد وصوره نهائياً.',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, false),
                                              child: const Text('إلغاء'),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, true),
                                              child: const Text('حذف'),
                                            ),
                                          ],
                                        ),
                                      );

                                      if (confirm == true) {
                                        await deleteFolder(folder);
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('حذف المجلد'),
                                    ),
                                  ],
                                ),
                                onTap: () => openFolder(folder),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

// ==========================================
// تفاصيل المجلد
// ==========================================

class FolderPage extends StatefulWidget {
  final PostFolder folder;
  final Future<void> Function() onChanged;

  const FolderPage({
    super.key,
    required this.folder,
    required this.onChanged,
  });

  @override
  State<FolderPage> createState() => _FolderPageState();
}

class _FolderPageState extends State<FolderPage> {
  final ImagePicker picker = ImagePicker();

  PostFolder get folder => widget.folder;

  Future<void> save() async {
    await widget.onChanged();
  }

  Future<void> addImages() async {
    try {
      final picked = await picker.pickMultiImage(imageQuality: 90);

      if (picked.isEmpty) return;

      final appDirectory = await getApplicationDocumentsDirectory();

      final folderDirectory =
          Directory('${appDirectory.path}/folder_${folder.id}');

      if (!await folderDirectory.exists()) {
        await folderDirectory.create(recursive: true);
      }

      for (final image in picked) {
        final extension = image.name.contains('.')
            ? image.name.split('.').last
            : 'jpg';

        final destination =
            '${folderDirectory.path}/${DateTime.now().microsecondsSinceEpoch}.$extension';

        await File(image.path).copy(destination);
        folder.images.add(destination);
      }

      await save();

      if (mounted) setState(() {});

      showMessage('تمت إضافة ${picked.length} صورة');
    } catch (e) {
      showMessage('حدث خطأ أثناء اختيار الصور');
    }
  }

  Future<void> deleteImage(String path) async {
    final file = File(path);

    if (await file.exists()) {
      await file.delete();
    }

    setState(() => folder.images.remove(path));
    await save();
  }

  Future<void> selectSchedule() async {
    final date = await showDatePicker(
      context: context,
      initialDate: folder.publishDate != null &&
              folder.publishDate!.isAfter(DateTime.now())
          ? folder.publishDate!
          : DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: ThemeData.dark(),
        child: child!,
      ),
    );

    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: folder.publishDate != null
          ? TimeOfDay.fromDateTime(folder.publishDate!)
          : const TimeOfDay(hour: 18, minute: 0),
    );

    if (time == null || !mounted) return;

    final scheduled = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );

    if (!scheduled.isAfter(DateTime.now())) {
      showMessage('اختر موعداً في المستقبل');
      return;
    }

    folder.publishDate = scheduled;
    folder.published = false;

    await NotificationService.schedule(folder);
    await save();

    if (mounted) setState(() {});

    showMessage('تم حفظ موعد النشر والتنبيه');
  }

  Future<void> cancelSchedule() async {
    await NotificationService.cancel(folder.id);
    folder.publishDate = null;
    await save();

    if (mounted) setState(() {});
    showMessage('تم إلغاء موعد النشر');
  }

  Future<void> shareImages() async {
    final existingFiles = <XFile>[];

    for (final path in folder.images) {
      if (await File(path).exists()) {
        existingFiles.add(XFile(path));
      }
    }

    if (existingFiles.isEmpty) {
      showMessage('لا توجد صور صالحة للمشاركة');
      return;
    }

    try {
      await Share.shareXFiles(
        existingFiles,
        text: folder.description.isEmpty
            ? folder.name
            : '${folder.name}\n${folder.description}',
        subject: folder.name,
      );
    } catch (e) {
      showMessage('تعذرت مشاركة الصور');
    }
  }

  Future<void> openWhatsApp(String number) async {
    final uri = Uri.parse('https://wa.me/$number');

    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      showMessage('تعذر فتح واتساب');
    }
  }

  Future<void> openFacebook() async {
    final uri = Uri.parse('https://www.facebook.com/share/15T35VKvRJ7/');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      showMessage('تعذر فتح فيسبوك');
    }
  }

  Future<void> openInstagram() async {
    final uri = Uri.parse('https://www.instagram.com/lamst_fn77/');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      showMessage('تعذر فتح إنستجرام');
    }
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(folder.name),
        actions: [
          IconButton(
            onPressed: selectSchedule,
            icon: const Icon(Icons.calendar_month),
            tooltip: 'تحديد موعد النشر',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addImages,
        icon: const Icon(Icons.add_photo_alternate),
        label: const Text('إضافة صور'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (folder.description.isNotEmpty)
            Card(
              color: AppColors.surface,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(folder.description),
              ),
            ),
          Card(
            color: AppColors.surface,
            child: ListTile(
              leading: const Icon(
                Icons.notifications_active,
                color: AppColors.orange,
                size: 30,
              ),
              title: const Text('موعد النشر'),
              subtitle: Text(
                folder.publishDate == null
                    ? 'لم يتم تحديد موعد'
                    : formatDate(folder.publishDate!),
              ),
              trailing: folder.publishDate != null
                  ? IconButton(
                      onPressed: cancelSchedule,
                      icon: const Icon(Icons.close, color: AppColors.red),
                    )
                  : IconButton(
                      onPressed: selectSchedule,
                      icon: const Icon(Icons.edit_calendar),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'صور المجلد',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Text('${folder.images.length} صورة'),
            ],
          ),
          const SizedBox(height: 12),
          if (folder.images.isEmpty)
            Container(
              height: 150,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text(
                'أضف الصور إلى هذا المجلد',
                style: TextStyle(color: AppColors.muted),
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: folder.images.length,
              itemBuilder: (context, index) {
                final path = folder.images[index];

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        File(path),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.broken_image),
                      ),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: IconButton(
                        onPressed: () => deleteImage(path),
                        icon: const Icon(Icons.cancel, color: Colors.red),
                      ),
                    ),
                  ],
                );
              },
            ),
          const SizedBox(height: 20),
          const Text(
            'مشاركة المنشور',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: folder.images.isEmpty ? null : shareImages,
            icon: const Icon(Icons.share),
            label: const Text('مشاركة الصور واختيار التطبيق'),
          ),
          const SizedBox(height: 12),
          shareButton(
            'مشاركة عبر واتساب',
            Icons.chat,
            const Color(0xFF25D366),
            shareImages,
          ),
          const SizedBox(height: 8),
          shareButton(
            'فتح واتساب الأول',
            Icons.phone,
            const Color(0xFF128C7E),
            () => openWhatsApp('967730772670'),
          ),
          const SizedBox(height: 8),
          shareButton(
            'فتح واتساب الثاني',
            Icons.phone,
            const Color(0xFF128C7E),
            () => openWhatsApp('967775815168'),
          ),
          const SizedBox(height: 12),
          shareButton(
            'مشاركة صور على فيسبوك',
            Icons.facebook,
            const Color(0xFF1877F2),
            shareImages,
          ),
          const SizedBox(height: 8),
          shareButton(
            'مشاركة صور على إنستجرام',
            Icons.camera_alt,
            const Color(0xFFE1306C),
            shareImages,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: openFacebook,
            icon: const Icon(Icons.open_in_new),
            label: const Text('فتح حساب فيسبوك'),
          ),
          OutlinedButton.icon(
            onPressed: openInstagram,
            icon: const Icon(Icons.open_in_new),
            label: const Text('فتح حساب إنستجرام'),
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget shareButton(
    String title,
    IconData icon,
    Color color,
    VoidCallback action,
  ) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: folder.images.isEmpty && title.contains('مشاركة')
            ? null
            : action,
        icon: Icon(icon, color: Colors.white),
        label: Text(title),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }
}

// ==========================================
// تنسيق التاريخ
// ==========================================

String formatDate(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');

  return '${two(date.day)}/${two(date.month)}/${date.year}'
      ' - ${two(date.hour)}:${two(date.minute)}';
}