import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../utils/friendly_error.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/app_state.dart';
import '../models/chat_model.dart';
import '../models/phone_model.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../utils/formatters.dart';

class ChatScreen extends StatefulWidget {
  final PhoneListing? listing;
  final ChatThread? thread;
  const ChatScreen({super.key, this.listing, this.thread}) : assert(listing != null || thread != null);

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  late List<ChatMessage> _messages;
  String? _threadId;
  bool _loading = true;
  RealtimeChannel? _channel;
  final AudioRecorder _recorder=AudioRecorder();
  final AudioPlayer _player=AudioPlayer();
  Timer? _recordTimer;
  bool _recording=false; int _recordSeconds=0; String? _recordedPath; int _recordedDuration=0; String? _playingMessageId;
  StreamSubscription<void>? _playerCompleteSubscription;

  @override
  void initState() {
    super.initState();
    _messages = List.of(widget.thread?.messages ?? []);
    _threadId = widget.thread?.id;
    _initialize();
  }

  Future<void> _initialize() async {
    final appState = context.read<AppState>();
    try {
      if (_threadId == null) {
        final listing = widget.listing;
        if (listing == null) throw const AuthException('تعذر العثور على الإعلان لبدء المحادثة');
        _threadId = await appState.ensureChatThread(listing);
      }
      if (!mounted) return;
      // Subscribe before loading history so messages arriving during the initial
      // fetch are not lost. Merge by ID instead of overwriting realtime events.
      _channel = appState.subscribeToMessages(_threadId!, (message) {
        if (!mounted) return;
        setState(() {
          final index = _messages.indexWhere((item) => item.id == message.id);
          if (index >= 0) {
            _messages[index] = message;
          } else {
            _messages.add(message);
          }
          _messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
        });
        _scrollToBottom();
      });
      final messages = await appState.loadMessages(_threadId!);
      if (!mounted) return;
      setState(() {
        final merged = <String, ChatMessage>{};
        for (final message in messages) { merged[message.id] = message; }
        for (final message in _messages) { merged[message.id] = message; }
        _messages = merged.values.toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
        _loading = false;
      });
      _scrollToBottom();
    } catch (error) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error, fallback: 'تعذر تحميل المحادثة. تحقق من الاتصال ثم حاول مجدداً.'))),
        );
      }
    }
  }

  Future<void> _send({String? messageText}) async {
    final text = (messageText ?? _controller.text).trim();
    if (text.isEmpty || _threadId == null) return;
    final appState = context.read<AppState>();
    try {
      final sent = await appState.sendMessage(threadId: _threadId!, text: text);
      if (messageText == null && sent != null && _controller.text.trim() == text) _controller.clear();
      if (mounted && sent != null) {
        setState(() {
          if (!_messages.any((message) => message.id == sent.id)) {
            _messages.add(sent);
          }
        });
        _scrollToBottom();
      }
    } on AuthException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } on PostgrestException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(error, fallback: 'تعذر إرسال الرسالة.'))));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(error, fallback: 'تعذر إرسال الرسالة. تحقق من الاتصال ثم حاول مجدداً.'))));
    }
  }

  Future<void> _toggleRecording() async {
    if(_recording){await _stopRecording();return;}
    if(!await _recorder.hasPermission()){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('لا يمكن التسجيل بدون إذن الميكروفون')));return;}
    final dir=await getTemporaryDirectory();final uid=context.read<AppState>().currentUser!.id;final path=dir.path+'/phonek_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder:AudioEncoder.aacLc,bitRate:128000,sampleRate:44100), path: path);
    setState(() {});
    _recording=true;_recordSeconds=0;_recordTimer=Timer.periodic(const Duration(seconds:1),(t){if(!mounted)return;setState(()=>_recordSeconds++);if(_recordSeconds>=120)_stopRecording();});setState(() {});
  }
  Future<void> _stopRecording() async {
    if(!_recording)return;_recordTimer?.cancel();final path=await _recorder.stop();_recording=false;
    if(path==null||_recordSeconds<1){_recordedPath=null;_recordedDuration=0;}else{_recordedPath=path;_recordedDuration=_recordSeconds;}if(mounted)setState(() {});
  }
  Future<void> _cancelRecording() async {if(_recording){_recordTimer?.cancel();await _recorder.cancel();}_recording=false;_recordedPath=null;_recordedDuration=0;if(mounted)setState(() {});}
  Future<void> _sendRecordedVoice() async {
    if(_recordedPath==null||_threadId==null)return;final uid=context.read<AppState>().currentUser!.id;final path='${_threadId!}/${uid}_${DateTime.now().millisecondsSinceEpoch}.m4a';
    try{await Supabase.instance.client.storage.from('chat-voice').uploadBinary(path,await File(_recordedPath!).readAsBytes(),fileOptions:const FileOptions(contentType:'audio/mp4',upsert:false));await context.read<AppState>().sendVoice(threadId:_threadId!,path:path,durationSeconds:_recordedDuration);_recordedPath=null;_recordedDuration=0;final messages=await context.read<AppState>().loadMessages(_threadId!);if(mounted)setState(()=>_messages=messages);}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(friendlyError(e,fallback:'تعذر إرسال الرسالة الصوتية.'))));}
  }
  String _duration(int seconds)=>'${(seconds~/60).toString().padLeft(2,'0')}:${(seconds%60).toString().padLeft(2,'0')}';

  Future<void> _sendLocation() async {
    if (_threadId == null) return;
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('اسمح بالوصول إلى الموقع لإرساله في الدردشة')),
          );
        }
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('فعّل خدمة الموقع في الهاتف ثم حاول مرة أخرى')),
          );
        }
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      await context.read<AppState>().sendLocation(
        threadId: _threadId!,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      final messages = await context.read<AppState>().loadMessages(_threadId!);
      if (mounted) {
        setState(() => _messages = messages);
        _scrollToBottom();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error, fallback: 'تعذر الحصول على الموقع وإرساله.'))),
        );
      }
    }
  }
  Future<void> _playVoice(ChatMessage m) async {
    final path=m.payload?['path']?.toString();if(path==null)return;
    if(_playingMessageId==m.id){await _player.stop();if(mounted)setState(()=>_playingMessageId=null);return;}
    try{
      final url=await Supabase.instance.client.storage.from('chat-voice').createSignedUrl(path,3600);
      await _playerCompleteSubscription?.cancel();
      _playingMessageId=m.id;
      if(mounted)setState(() {});
      _playerCompleteSubscription=_player.onPlayerComplete.listen((_){if(mounted)setState(()=>_playingMessageId=null);});
      await _player.play(UrlSource(url));
    }
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(friendlyError(e,fallback:'تعذر تشغيل الرسالة الصوتية.'))));}
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(widget.thread?.otherUserName ?? widget.listing?.seller.name ?? 'مستخدم PhoneK', style: PhoneKTypography.sectionTitle),
            Text(widget.listing?.title ?? widget.thread?.phoneTitle ?? 'إعلان PhoneK', style: PhoneKTypography.helper.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.symmetric(vertical: PhoneKSpacing.sm),
            child: Text(
              'التقِ بالبائع في مكان عام ونهاري، ولا تدفع قبل المعاينة',
              textAlign: TextAlign.center,
              style: PhoneKTypography.helper.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary))
                : _messages.isEmpty
                    ? Center(child: Text('ابدأ المحادثة الآن', style: PhoneKTypography.body.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)))
                    : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(PhoneKSpacing.md),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) => _buildBubble(_messages[index]),
                  ),
          ),
          _composer(),
        ],
      ),
    );
  }

  Widget _buildBubble(ChatMessage m) {
    final isMe = m.senderId == context.read<AppState>().currentUser?.id;
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: PhoneKSpacing.md),
        padding: const EdgeInsets.symmetric(horizontal: PhoneKSpacing.lg, vertical: PhoneKSpacing.md),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        decoration: BoxDecoration(
          color: isMe ? colors.primary : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isMe ? 18 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 18),
          ),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 3))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if(m.type==MessageType.swap) _swapCard(m,isMe) else if(m.type==MessageType.location) ...[
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.location_on, size: 22),
                const SizedBox(width: 6),
                const Text('موقع', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'فتح الموقع',
                  onPressed: () async {
                    final p = m.payload ?? const {};
                    final lat = (p['latitude'] as num?)?.toDouble();
                    final lng = (p['longitude'] as num?)?.toDouble();
                    if (lat == null || lng == null) return;
                    await launchUrl(
                      Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                  icon: const Icon(Icons.open_in_new, size: 18),
                ),
              ]),
            ] else if(m.type==MessageType.voice) ...[
              Row(mainAxisSize:MainAxisSize.min,children:[IconButton(onPressed:()=>_playVoice(m),icon:Icon(_playingMessageId==m.id?Icons.pause_circle:Icons.play_circle)),Text(_duration((m.payload?['duration_seconds'] as num?)?.toInt()??0))]),
            ] else Text(m.displayText, style: PhoneKTypography.body.copyWith(color: isMe ? colors.onPrimary : colors.onSurface)),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppFormatters.timeAgo(m.timestamp),
                  style: PhoneKTypography.helper.copyWith(color: isMe ? colors.onPrimary.withValues(alpha: 0.72) : colors.onSurfaceVariant),
                ),
                if (isMe) ...[
                  const SizedBox(width: 4),
                  Icon(
                    m.status == MessageStatus.read ? Icons.done_all : Icons.done,
                    size: 12,
                    color: m.status == MessageStatus.read ? Colors.blue[800] : Colors.black45,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _swapCard(ChatMessage m,bool isMe) {
    final p=m.payload??{};final status=p['status']?.toString()??'pending';final sellerId=widget.listing?.seller.id;final sellerIsCurrent=sellerId!=null&&context.read<AppState>().currentUser?.id==sellerId;
    final statusText=status=='accepted'?'تم القبول':status=='rejected'?'تم الرفض':'بانتظار الرد';
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('عرض تبديل',style:TextStyle(fontWeight:FontWeight.bold)),
      Text('الموديل: '+(p['model']?.toString()??'—')),Text('الحالة: '+(p['condition']?.toString()??'—')),
      Text((p['diff_amount']??0).toString()=='0'?'بدون فرق':(p['diff_direction']=='pay'?'أدفع الفرق: ':'أطلب الفرق: ')+(p['diff_amount']??0).toString()+' ج.س'),
      const SizedBox(height: PhoneKSpacing.xs),Text(statusText,style:PhoneKTypography.body.copyWith(color:Theme.of(context).colorScheme.primary,fontWeight:FontWeight.bold)),
      if(sellerIsCurrent&&status=='pending')Row(children:[TextButton(onPressed:()=>_respondSwap(m,true),child:const Text('قبول')),TextButton(onPressed:()=>_respondSwap(m,false),child:const Text('رفض'))]),
    ]);
  }
  Future<void> _respondSwap(ChatMessage m,bool accept) async {
    try{await Supabase.instance.client.rpc('respond_to_swap',params:{'p_message_id':m.id,'p_accept':accept});final messages=await context.read<AppState>().loadMessages(_threadId!);if(mounted)setState(()=>_messages=messages);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(friendlyError(e,fallback:'تعذر تحديث عرض التبديل.'))));}
  }

  Widget _composer() {
    const quick = ['متاح؟', 'آخر سعر؟', 'وين الموقع؟'];
    final sellerId = widget.thread?.sellerId ?? widget.listing?.seller.id;
    final isSeller = sellerId != null && sellerId == context.read<AppState>().currentUser?.id;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_loading && !isSeller)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: PhoneKSpacing.sm),
              child: Row(
                children: quick.map((text) => Padding(
                  padding: const EdgeInsets.only(left: PhoneKSpacing.sm),
                  child: ActionChip(
                    label: Text(text),
                    onPressed: _threadId == null ? null : () => _send(messageText: text),
                  ),
                )).toList(),
              ),
            ),
          if (_recording || _recordedPath != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PhoneKSpacing.md, vertical: PhoneKSpacing.sm),
              child: Row(children: [
                if (_recording) const Icon(Icons.fiber_manual_record, color: Colors.red, size: 12),
                const SizedBox(width: 6),
                Text(_duration(_recordSeconds), style: const TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  tooltip: 'إلغاء التسجيل',
                  onPressed: _cancelRecording,
                  icon: const Icon(Icons.close),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  onPressed: _recording
                      ? () async {
                          await _stopRecording();
                          await _sendRecordedVoice();
                        }
                      : _sendRecordedVoice,
                  icon: const Icon(Icons.send, size: 18),
                  label: const Text('إرسال'),
                ),
              ]),
            ),
          if (!_recording && _recordedPath == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PhoneKSpacing.sm, vertical: PhoneKSpacing.sm),
              child: Row(children: [
                IconButton(
                  tooltip: 'إرسال الموقع الحالي',
                  icon: Icon(Icons.location_on_outlined, color: Theme.of(context).colorScheme.primary),
                  onPressed: _threadId == null ? null : _sendLocation,
                ),
                IconButton(tooltip: _recording ? 'إيقاف التسجيل' : 'تسجيل رسالة صوتية', onPressed: _toggleRecording, icon: Icon(Icons.mic, color: Theme.of(context).colorScheme.primary)),
                Expanded(child: TextField(controller: _controller, decoration: const InputDecoration(hintText: 'اكتب رسالتك...'), onSubmitted: (_) => _send())),
                const SizedBox(width: 6),
                CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primary, child: IconButton(tooltip: 'إرسال الرسالة', icon: Icon(Icons.send, color: Theme.of(context).colorScheme.onPrimary, size: 18), onPressed: _send)),
              ]),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    _controller.dispose();
    _recordTimer?.cancel();
    _playerCompleteSubscription?.cancel();
    _recorder.dispose();
    _player.dispose();
    _scrollController.dispose();
    super.dispose();
  }
}
