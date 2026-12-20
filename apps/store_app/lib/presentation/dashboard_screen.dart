import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../domain/garment.dart';
import '../domain/persian.dart';
import 'common.dart';
import '../photo_tryon/catalog_tryon_screen.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  late int _tab = widget.initialTab;
  String? _selected;

  void _tryOn(Garment garment) {
    setState(() {
      _selected = garment.id;
      _tab = 1;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: _tab == 0
        ? AppBar(
            title: Text(ref.watch(storeNameProvider).value ?? 'بوتیک من'),
            actions: [
              IconButton(
                tooltip: 'قفل برنامه',
                onPressed: () async {
                  try {
                    await ref.read(accessProvider.notifier).lock();
                  } catch (error) {
                    if (context.mounted) {
                      showNotice(context, friendlyError(error));
                    }
                  }
                },
                icon: const Icon(Icons.lock_outline),
              ),
            ],
          )
        : null,
    body: _tab == 0
        ? _operatorView()
        : SafeArea(
            bottom: false,
            child: CatalogTryonScreen(
              initialGarmentId: _selected,
              onAdd: () {
                setState(() => _tab = 0);
                context.push('/garment/new');
              },
            ),
          ),
    floatingActionButton: _tab == 0
        ? FloatingActionButton.extended(
            key: const Key('add-garment'),
            onPressed: () => context.push('/garment/new'),
            icon: const Icon(Icons.add),
            label: const Text('افزودن لباس'),
          )
        : null,
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (index) {
        if (_tab != index) {
          setState(() {
            _selected = null;
            _tab = index;
          });
        }
      },
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.checkroom_outlined),
          selectedIcon: Icon(Icons.checkroom),
          label: 'لباس‌ها',
        ),
        NavigationDestination(
          icon: Icon(Icons.camera_alt_outlined),
          selectedIcon: Icon(Icons.camera_alt),
          label: 'اتاق پرو',
        ),
      ],
    ),
  );

  Widget _operatorView() => ref
      .watch(catalogProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            ErrorRetry(onRetry: () => ref.invalidate(catalogProvider)),
        data: (items) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(catalogProvider);
            await ref.read(catalogProvider.future);
          },
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView.builder(
                itemCount: items.length + 1,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    if (items.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 64),
                        child: Column(
                          children: [
                            Icon(
                              Icons.checkroom_rounded,
                              size: 74,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'اولین لباس را اضافه کن',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 22,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'عکس لباس را بارگذاری کن، بعد در اتاق پرو آن را روی عکس خودت ببین.',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        'لباس‌های من',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    );
                  }
                  final garment = items[index - 1];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => context.push('/garment/${garment.id}'),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 80,
                                child: GarmentPhoto(
                                  path: garment.photos['front'],
                                  height: 100,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    garment.name,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    garment.effectivePrice == null
                                        ? 'قیمت مشخص نشده'
                                        : '${faNumber(garment.effectivePrice!)} تومان',
                                  ),
                                  Text(_status(garment)),
                                ],
                              ),
                            ),
                            if (garment.photoTryonEligible)
                              FilledButton.tonal(
                                key: ValueKey('try-${garment.id}'),
                                onPressed: () => _tryOn(garment),
                                child: const Text('پرو'),
                              )
                            else
                              const Icon(Icons.chevron_left),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );

  String _status(Garment garment) {
    if (garment.isDraft) return 'پیش‌نویس';
    if (!garment.isActive || garment.archived) return 'غیرفعال';
    if (garment.stock == 0) return 'ناموجود';
    return garment.stock == null
        ? 'موجودی مشخص نشده'
        : '${faNumber(garment.stock!)} عدد موجود';
  }
}
