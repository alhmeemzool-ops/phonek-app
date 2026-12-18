import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../utils/formatters.dart';
import 'chat_screen.dart';

class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final threads = appState.chatThreads;
    return Scaffold(
      appBar: AppBar(
        title: Text('المحادثات', style: PhoneKTypography.sectionTitle),
        actions: [IconButton(onPressed: appState.loadChatThreads, icon: const Icon(Icons.refresh), tooltip: 'تحديث')],
      ),
      body: threads.isEmpty
          ? RefreshIndicator(
              onRefresh: appState.loadChatThreads,
              child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
                SizedBox(height: 150),
                Icon(Icons.forum_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
                SizedBox(height: 16),
                Center(child: Text('لا توجد محادثات بعد', style: PhoneKTypography.sectionTitle)),
                SizedBox(height: 6),
                Center(child: Text('ابدأ محادثة من صفحة أي إعلان', style: PhoneKTypography.body.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))),
              ]),
            )
          : RefreshIndicator(
              onRefresh: appState.loadChatThreads,
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(PhoneKSpacing.md),
                itemCount: threads.length,
                separatorBuilder: (_, __) => const SizedBox(height: PhoneKSpacing.sm),
                itemBuilder: (context, index) {
                  final thread = threads[index];
                  final last = thread.lastMessage;
                  final unread = thread.unreadCount;
                  return Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _openThread(context, appState, thread),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: PhoneKSpacing.md, vertical: PhoneKSpacing.sm),
                        child: Row(children: [
                          Stack(children: [
                            CircleAvatar(radius: 27, backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest, child: Text(AppFormatters.firstChar(thread.otherUserName), style: PhoneKTypography.sectionTitle.copyWith(color: Theme.of(context).colorScheme.primary))),
                            if (thread.otherUserOnline) Positioned(bottom: 1, right: 1, child: Container(width: 12, height: 12, decoration: BoxDecoration(color: PhoneKColors.success, shape: BoxShape.circle, border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2)))),
                          ]),
                          const SizedBox(width: PhoneKSpacing.md),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [Expanded(child: Text(thread.otherUserName, style: PhoneKTypography.sectionTitle)), if (last != null) Text(AppFormatters.timeAgo(last.timestamp), style: PhoneKTypography.helper.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))]),
                            const SizedBox(height: 5),
                            Text(thread.phoneTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: PhoneKTypography.helper.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 3),
                            Text(last?.displayText ?? 'ابدأ المحادثة الآن', maxLines: 1, overflow: TextOverflow.ellipsis, style: PhoneKTypography.body.copyWith(color: unread > 0 ? Theme.of(context).colorScheme.onSurface : Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.normal)),
                          ])),
                          if (unread > 0) ...[const SizedBox(width: 8), Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4), decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, shape: BoxShape.circle), child: Text('$unread', style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 11, fontWeight: FontWeight.w800)))],
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }

  void _openThread(BuildContext context, AppState appState, dynamic thread) {
    final matches = appState.listings.where((listing) => listing.id == thread.phoneListingId).toList();
    final listing = matches.isEmpty ? null : matches.first;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(listing: listing, thread: thread)));
  }
}
