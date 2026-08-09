import 'package:flutter/material.dart';

import '../data/study_data.dart';
import 'zaoju_page.dart';
import 'zuci_page.dart';

class ZuciZaojuPage extends StatefulWidget {
  const ZuciZaojuPage({super.key});

  @override
  State<ZuciZaojuPage> createState() => _ZuciZaojuPageState();
}

class _ZuciZaojuPageState extends State<ZuciZaojuPage> {
  StudyLevel _level = StudyLevel.primary;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('组词造句'),
          bottom: const TabBar(
            tabs: [
              Tab(text: '组词'),
              Tab(text: '造句'),
            ],
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Row(
                children: [
                  Text(
                    '水平：',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SegmentedButton<StudyLevel>(
                      segments: StudyLevel.values
                          .map(
                            (l) => ButtonSegment(
                              value: l,
                              label: Text(l.label),
                            ),
                          )
                          .toList(),
                      selected: {_level},
                      onSelectionChanged: (selection) {
                        setState(() => _level = selection.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: TabBarView(
                children: [
                  ZuciTab(level: _level),
                  ZaojuTab(level: _level),
                ],
              ),
            ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
