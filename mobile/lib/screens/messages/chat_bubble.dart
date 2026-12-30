import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api.dart';
import '../../core/appearance.dart';
import '../../core/audio.dart';
import '../../core/chat_media.dart';
import '../../core/chat_translation.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/logo.dart';
import '../../widgets/chat_reactions_anim.dart';
import '../../widgets/emoji_text.dart';
import '../../widgets/twemoji_emoji.dart';
import '../../widgets/gif_picker.dart';
import '../../widgets/group_invite_card.dart';
import '../../widgets/link_preview.dart';
import '../../widgets/media.dart';
import '../../widgets/rich_body.dart';
import '../../widgets/pet_emote_overlay.dart';
import '../../widgets/pet_emote_model_view.dart';
import '../../widgets/song_chip.dart';
import '../../core/pet_emote_assets.dart';
import '../../core/pet_emote_motions.dart';
import '../reels/reels_screen.dart' show openReels;
import 'chat_style.dart';
import 'chat_video.dart';

/// Burbuja de un mensaje al estilo Messenger: esquinas agrupadas, color del estilo del chat, emojis grandes,
/// foto/voz cifradas y fotos de visualización única.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.palette,
    required this.first,
    required this.last,
    required this.onLongPress,
    this.showName = false,
    this.showAvatar = false,
    this.avatarSlot = false,
    this.replyName,
    this.onDoubleTap,
    this.onReplyTap,
    this.onLocationTap,
    this.onViewOnce,
    this.onUnlock,
    this.onAvatarTap,
    this.onPollVote,
    this.onReactions,
    this.highlight = false,
    this.showTime = false,
    this.timeColor,
    this.onWallpaper = false,
    this.isIx = false,
    this.ticks = false,
    this.read = false,
    this.senderIsAdmin = false,
    this.senderRole,
    this.allowSave = true,
    this.linkPreview = true,
    this.bubbleStyle = 'classic',
    this.onVideo,
  });

  /// Abre el visor de videos del chat.
  final ChatVideoOpener? onVideo;

  /// false en los grupos privados para quien no es administrador: no se guardan las fotos en el teléfono.
  final bool allowSave;
  final bool linkPreview;

  /// Palomitas de estado (solo mensajes propios): una gris enviada, dos cian leído.
  final bool ticks;
  final bool read;
  final bool senderIsAdmin;

  /// Rol de quien envía en el grupo (`owner`, `admin`, `moderator`): se muestra su insignia junto al nombre.
  final String? senderRole;
  final String bubbleStyle;

  final Message message;
  final ChatPalette palette;
  final Future<void> Function(Message message, int option)? onPollVote;

  /// Primera y última burbuja seguida de la misma persona.
  final bool first;
  final bool last;

  /// Grupos: nombre sobre la primera burbuja de otra persona.
  final bool showName;

  /// Foto pequeña junto a la última burbuja de otra persona (con [avatarSlot] se reserva el espacio).
  final bool showAvatar;
  final bool avatarSlot;
  final String Function(MessageReply reply)? replyName;
  final VoidCallback onLongPress;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onReplyTap;
  final VoidCallback? onLocationTap;
  final VoidCallback? onViewOnce;

  /// El chat está cifrado y faltan sus claves en este teléfono.
  final VoidCallback? onUnlock;

  /// Toque en las reacciones: quién reaccionó (sin él, abre el menú del mensaje).
  final VoidCallback? onReactions;
  final VoidCallback? onAvatarTap;
  final bool highlight;
  final bool showTime;
  final Color? timeColor;
  final bool onWallpaper;
  final bool isIx;

  static const _big = Radius.circular(17);
  static const _tailCorner = Radius.circular(3);

  static Color _nameColor(int seed) {
    final colors = [Tx.purple, Tx.blue, Tx.cyan, Tx.success, Tx.warning, Tx.danger];
    return colors[seed.abs() % colors.length];
  }

  @override
  Widget build(BuildContext context) {
    final m = message;
    final mine = m.isMine;
    final tailed = last && !isIx;
    final radius = mine
        ? BorderRadius.only(topLeft: _big, bottomLeft: _big, topRight: _big, bottomRight: tailed ? _tailCorner : _big)
        : BorderRadius.only(topRight: _big, bottomRight: _big, topLeft: _big, bottomLeft: tailed ? _tailCorner : _big);
    final outBg = ChatPalette.outgoingBubble(palette);
    final ixMine = isIx && mine;
    final ixReply = isIx && !mine;
    final bubbleFg = ixMine ? Colors.white : (mine ? ChatPalette.outgoingForeground(palette) : ChatPalette.incomingForeground());
    final fg = bubbleFg;
    final soft = bubbleFg.withAlpha((ixMine || (mine && !ChatPalette.lightBubble(outBg))) ? 210 : (Appearance.instance.liquidGlass ? 205 : 165));
    final bubbleLink = ixMine
        ? Colors.white
        : (mine
            ? (ChatPalette.lightBubble(outBg) ? palette.end : Colors.white)
            : Tx.accent);
    final p = m.payload;
    final text = ChatTranslation.instance.textFor(m);
    final autoReply = m.context == 'auto_reply' && !m.deleted;
    final isVideo = !m.deleted && m.viewOnce == null && !m.mediaCleared && (m.video != null || p?.type == 'video');
    final emojiOnly = !m.deleted && !isVideo && text.isNotEmpty && isOnlyEmoji(text) && m.reply == null && !m.forwarded && m.story == null && !autoReply;

    final darkBubble = ixMine || (mine ? !ChatPalette.lightBubble(outBg) : Tx.isDark);
    final head = <Widget>[];
    if (showName && !mine && m.sender != null && !m.deleted) {
      head.add(Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: EmojiText(m.sender!.displayName,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, weight: FontWeight.w700, color: _nameColor(m.sender!.id))),
          ),
          if (m.sender!.isVerified) ...[const SizedBox(width: 4), const VerifiedBadge(size: 13)],
          if (senderRole != null && senderRole != 'member')
            ...[const SizedBox(width: 5), GroupRoleBadge(role: senderRole!, compact: true)]
          else if (senderIsAdmin)
            ...[const SizedBox(width: 5), const GroupRoleBadge(role: 'admin', compact: true)],
        ]),
      ));
    }
    if (autoReply) {
      head.add(Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(CupertinoIcons.bolt_fill, size: 11, color: soft),
          const SizedBox(width: 4),
          Text(tr('Respuesta automática'), style: Tx.body(12, weight: FontWeight.w600, color: soft)),
        ]),
      ));
    }
    if (m.forwarded && !m.deleted) {
      head.add(Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(CupertinoIcons.arrowshape_turn_up_right_fill, size: 11, color: soft),
          const SizedBox(width: 4),
          Text(tr('Reenviado'), style: Tx.body(12, color: soft).copyWith(fontStyle: FontStyle.italic)),
        ]),
      ));
    }
    final reply = m.reply;
    if (reply != null && !m.deleted) {
      final bar = mine ? (darkBubble ? Colors.white : palette.accent) : Tx.accent;
      head.add(GestureDetector(
        onTap: onReplyTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 5),
          constraints: const BoxConstraints(minWidth: 140, maxWidth: 260),
          decoration: BoxDecoration(
            color: darkBubble ? Colors.white.withAlpha(30) : Colors.black.withAlpha(13),
            borderRadius: BorderRadius.circular(8),
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(width: 4, color: bar),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 10, 7),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    TxEmojiText(replyName?.call(reply) ?? (reply.isMine ? tr('Tú') : reply.senderName),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, weight: FontWeight.w700, color: bar)),
                    const SizedBox(height: 1),
                    TxEmojiText(reply.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(13, color: soft, height: 1.25)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ));
    }
    Widget meta({bool overlay = false, Color? color}) {
      final c = color ?? (overlay ? Colors.white : soft);
      return Row(mainAxisSize: MainAxisSize.min, children: [
        if (m.pinned) ...[Icon(CupertinoIcons.pin_fill, size: 10, color: c), const SizedBox(width: 3)],
        if (m.expiresAt != null) ...[Icon(CupertinoIcons.timer, size: 10, color: c), const SizedBox(width: 3)],
        if (m.isEdited) ...[Text(tr('Editado'), style: Tx.body(11, color: c)), const SizedBox(width: 4)],
        if (m.createdAt != null) Text(chatClock12(m.createdAt), style: Tx.body(11, color: c)),
        if (ticks && mine && !m.deleted) ...[const SizedBox(width: 3), _Ticks(read: read, color: c)],
      ]);
    }

    final content = <Widget>[];
    var mediaOnly = false;
    var bare = false;
    var metaInline = false;
    var photoLike = false;
    var videoLayout = false;
    var imageLayout = false;
    var hideCaption = false;
    if (m.deleted) {
      content.add(Text(tr('Mensaje eliminado'), style: Tx.body(14.5, color: soft).copyWith(fontStyle: FontStyle.italic)));
    } else if (m.viewOnce != null) {
      content.add(_ViewOnceTile(message: m, mine: mine, onTap: onViewOnce));
    } else if (m.encrypted && p == null) {
      content.add(Text(
        m.undecryptable ? tr('Mensaje no disponible') : tr('Cargando…'),
        style: Tx.body(14, color: soft).copyWith(fontStyle: FontStyle.italic),
      ));
    } else if (m.mediaCleared && (m.file != null || m.imageUrl == null) && (p?.file != null || (m.body ?? '').isEmpty && m.gif == null && m.location == null)) {
      content.add(Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(CupertinoIcons.trash_slash, size: 14, color: soft),
        const SizedBox(width: 6),
        Flexible(child: Text(tr('Archivo eliminado para liberar espacio'), style: Tx.body(14, color: soft).copyWith(fontStyle: FontStyle.italic))),
      ]));
    } else if (m.context == 'gift_thanks') {
      content.add(Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(colors: [Tx.alpha(Tx.purple, .22), Tx.alpha(Tx.blue, .12)]),
          border: Border.all(color: Tx.alpha(Tx.purple500, .3)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(CupertinoIcons.heart_fill, size: 16, color: Tx.like),
          const SizedBox(width: 8),
          Flexible(
            child: TxEmojiText(
              (m.body != null && m.body!.trim().isNotEmpty) ? m.body! : tr('¡Gracias por el regalo!'),
              style: Tx.body(14.5, weight: FontWeight.w700, color: fg),
            ),
          ),
        ]),
      ));
    } else if (m.context == 'pet_emote' && m.gif != null) {
      final emote = m.gif!;
      final pack = PetEmoteAssets.itemForKey(emote.id)?.pack;
      final clip = emote.animation ??
          PetEmoteMotions.parseClipFromGif(kind: emote.kind, url: emote.url) ??
          PetEmoteMotions.clipFor(pack: pack, motionId: emote.motion);
      content.add(GestureDetector(
        onTap: () {
          unawaited(PetEmoteAssets.ensureKey(emote.id));
          // Permitir repetir overlay aunque ya se haya visto.
          playedPetEmoteOverlays.remove(m.id);
          unawaited(showPetEmoteOverlay(
            context,
            messageId: m.id,
            emoteKey: emote.id,
            title: emote.title.isNotEmpty ? emote.title : tr('Emote'),
            animationName: clip,
            motionId: emote.motion,
            pack: pack,
          ));
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(CupertinoIcons.paw, size: 14, color: soft),
            const SizedBox(width: 5),
            Text(mine ? tr('Enviaste un emote') : tr('Emote de mascota'), style: Tx.body(12.5, weight: FontWeight.w600, color: soft)),
          ]),
          const SizedBox(height: 8),
          Container(
            width: 176,
            height: 176,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Tx.alpha(Colors.white, .22), width: 1),
              boxShadow: [BoxShadow(color: Tx.alpha(const Color(0xFF000000), .28), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(fit: StackFit.expand, children: [
              PetEmoteModelView(
                emoteKey: emote.id,
                height: 176,
                pack: pack,
                animationName: clip,
                motionId: emote.motion,
                borderRadius: BorderRadius.zero,
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(10, 22, 10, 9),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Tx.alpha(const Color(0xFF000000), .7)],
                      ),
                    ),
                    child: TxEmojiText(
                      emote.title.isNotEmpty ? emote.title : tr('Emote'),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Tx.display(15, weight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IgnorePointer(
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(color: Tx.alpha(const Color(0xFF000000), .45), shape: BoxShape.circle),
                    child: const Icon(CupertinoIcons.arrow_clockwise, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 6),
          Text(tr('Toca para repetir'), style: Tx.body(11, color: soft)),
        ]),
      ));
    } else if (m.gift != null) {
      final gift = m.gift!;
      final price = m.giftPrice?.formatted;
      content.add(Column(crossAxisAlignment: CrossAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(CupertinoIcons.gift_fill, size: 14, color: soft),
          const SizedBox(width: 5),
          Text(mine ? tr('Enviaste un regalo') : tr('Te envió un regalo'), style: Tx.body(12.5, weight: FontWeight.w600, color: soft)),
        ]),
        const SizedBox(height: 8),
        GifView(gif: gift, maxWidth: 150, maxHeight: 150),
        const SizedBox(height: 6),
        Text(gift.title, textAlign: TextAlign.center, style: Tx.body(15, weight: FontWeight.w700, color: fg)),
        if (price != null && price.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(price, style: Tx.body(12.5, weight: FontWeight.w700, color: soft)),
        ],
        Text(gift.isSticker ? tr('Sticker') : tr('GIF'), style: Tx.body(11, color: soft)),
      ]));
    } else {
      final story = m.story;
      if (story != null) content.add(_StoryRefRow(message: m, story: story, soft: soft));
      if (m.context == 'note_reply' && m.noteText != null) {
        content.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(mine ? tr('Respondiste a su nota') : tr('Respondió a tu nota'), style: Tx.body(12, color: soft)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: mine ? Colors.white.withAlpha(38) : Tx.surface4, borderRadius: BorderRadius.circular(16)),
              child: Text(m.noteText!, style: Tx.body(13.5, weight: FontWeight.w600, color: fg)),
            ),
          ]),
        ));
      }
      final type = p?.type;
      final hasImage = m.imageUrl != null || m.video != null || type == 'image' || type == 'video';
      final gif = m.gif ?? (type == 'gif' && p?.gif != null ? Gif.fromJson(_gifJson(p!.gif!)) : null);
      final location = m.location ?? (type == 'location' && p?.location != null ? MessageLocation.maybe(p!.location) : null);
      final localImage = m.localPath != null && m.video == null && m.voice == null && type != 'video' && type != 'voice';
      if (m.imageUrl != null || localImage || type == 'image') {
        imageLayout = content.isEmpty;
        if (!imageLayout) {
          content.add(ChatImage(
            message: m,
            room: 230,
            allowSave: allowSave,
            builder: (_, __, image) => image(BorderRadius.circular(14)),
          ));
        }
      } else if (m.video != null || type == 'video') {
        videoLayout = story == null;
        if (!videoLayout) {
          content.add(ChatVideoTile(
            message: m,
            size: chatVideoSize(chatVideoAspect(m), 230),
            radius: BorderRadius.circular(14),
            onOpen: onVideo,
          ));
        }
      }
      if (gif != null) content.add(GifView(gif: gif, maxWidth: 200, maxHeight: 200));
      if (location != null) content.add(_LocationCard(location: location, mine: mine, onTap: onLocationTap));
      final shared = m.sharedCard;
      if (shared != null) content.add(_SharedPostCard(card: shared, mine: mine));
      final poll = m.poll;
      if (poll != null) {
        content.add(_ChatPollCard(message: m, poll: poll, mine: mine, palette: palette, onVote: onPollVote));
      }
      if (m.voice != null) {
        content.add(VoicePlayer(voice: m.voice!, playKey: 'voice:${m.id}', mine: mine, palette: palette));
      } else if (type == 'voice') {
        content.add(_SecureVoice(message: m, mine: mine, palette: palette));
      }
      if (m.song != null) {
        content.add(SizedBox(width: 250, child: SongChip(song: m.song!, playKey: 'msg:${m.id}', compact: true)));
      }
      final caption = type == 'voice' ? '' : text;
      if (imageLayout) videoLayout = true;
      if (videoLayout) mediaOnly = caption.isEmpty;
      if (videoLayout) {
        photoLike = mediaOnly;
        bare = mediaOnly && head.isEmpty;
        metaInline = !mediaOnly;
      } else if (linkPreview && content.isEmpty && !emojiOnly && !m.isStoryReaction) {
        final invite = GroupInviteCard.extractCode(caption);
        if (invite != null) {
          hideCaption = GroupInviteCard.isOnlyLink(caption);
          content.add(Padding(
            padding: const EdgeInsets.only(top: 3),
            child: GroupInviteCard(
              key: ValueKey('invite-${m.id}-$invite'),
              code: invite,
              compact: true,
              fallback: hideCaption
                  ? SizedBox(
                      width: 248,
                      child: RichBody(caption, onlyLinks: true, style: Tx.body(16, color: fg, height: 1.3), linkColor: bubbleLink),
                    )
                  : null,
            ),
          ));
        } else if (LinkPreviewCard.firstUrl(caption) case final link?) {
          content.add(SizedBox(width: 250, child: LinkPreviewCard(url: link, compact: true, onDark: darkBubble)));
        }
      }
      if (caption.isNotEmpty && !videoLayout && !hideCaption) {
        if (content.isNotEmpty) content.add(const SizedBox(height: 6));
        if (emojiOnly) {
          content.add(ChatBigEmoji(text: caption));
        } else if (m.isStoryReaction) {
          content.add(TxEmojiText(caption, style: const TextStyle(fontSize: 44, height: 1.1)));
        } else {
          metaInline = true;
          content.add(Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 8,
            children: [
              RichBody(caption, onlyLinks: true, style: Tx.body(16, color: fg, height: ixReply ? 1.42 : 1.3), linkColor: bubbleLink),
              if (showTime) Padding(padding: const EdgeInsets.only(top: 4, bottom: 0), child: meta()),
            ],
          ));
        }
      }
      if (!videoLayout) {
        mediaOnly = caption.isEmpty && poll == null && (hasImage || gif != null) && story == null;
        photoLike = mediaOnly && (hasImage || (gif != null && !gif.isSticker));
        bare = (mediaOnly && gif != null && gif.isSticker) || emojiOnly || m.isStoryReaction && caption.isNotEmpty && story == null;
        if (mediaOnly && hasImage) bare = true;
      }
    }
    if (ixReply && first && !m.deleted && !bare) {
      content.insert(
        0,
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const IxLogo(size: 16, circular: true),
            const SizedBox(width: 6),
            Text('IX', style: Tx.display(12, weight: FontWeight.w700, color: Tx.accent)),
            const SizedBox(width: 5),
            const IxBadge(compact: true),
          ]),
        ),
      );
    }
    if (head.isNotEmpty) {
      if (bare && !emojiOnly) {
        bare = false;
        mediaOnly = true;
      }
      if (!bare) {
        content.insertAll(
            0,
            mediaOnly
                ? [Padding(padding: const EdgeInsets.fromLTRB(6, 3, 6, 0), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: head))]
                : head);
      }
    }
    final showMeta = showTime && !m.isSystem;
    final overlayMeta = showMeta && !metaInline && photoLike;
    final metaBelow = showMeta && !metaInline && !overlayMeta && bare;
    if (showMeta && !metaInline && !overlayMeta && !metaBelow) {
      content.add(Padding(padding: const EdgeInsets.only(top: 3), child: meta()));
    }

    final style = bubbleStyle;
    final styledRadius = switch (style) {
      'pill' => BorderRadius.circular(24),
      'sharp' => BorderRadius.circular(6),
      'outline' => BorderRadius.circular(16),
      'glass' => BorderRadius.circular(20),
      _ => radius,
    };
    final baseBubbleColor = highlight
        ? Tx.alpha(palette.accent, mine ? .72 : .28)
        : (mine
            ? ChatPalette.outgoingBubble(palette)
            : (ixReply ? (Tx.isDark ? Tx.surface2 : Tx.surface1) : ChatPalette.incomingBubble(onWallpaper: onWallpaper, palette: palette)));
    final liquid = Appearance.instance.liquidGlass && style != 'outline' && !highlight && !bare && !Appearance.instance.highContrast;
    // Conserva el contraste del texto cuando el fondo del chat es distinto del tema.
    final lightInk = bubbleFg.computeLuminance() > .5;
    final mismatched = lightInk != onWallpaper || onWallpaper != Tx.isDark;
    // Con letras claras sobre un fondo claro, se usa un tono más intenso para conservar la lectura.
    final deepen = mine && !ixMine && lightInk && !onWallpaper && baseBubbleColor.computeLuminance() > .18;
    final liquidTint = deepen ? Color.lerp(baseBubbleColor, palette.end, .7)! : baseBubbleColor;
    final baseAlpha = !mismatched
        ? .34
        : deepen
            ? .72
            : (ixMine ? .78 : .7);
    final shift = Appearance.instance.glassShift;
    final liquidAlpha = shift < 0 ? baseAlpha + (.95 - baseAlpha) * -shift : baseAlpha * (1 - (mismatched ? .12 : .3) * shift);
    final bubbleColor = switch (style) {
      'outline' when !highlight => Tx.alpha(mine ? palette.accent : (Tx.isDark ? Tx.surface3 : Colors.white), mine ? .12 : .70),
      _ when liquid => Tx.alpha(liquidTint, liquidAlpha),
      'glass' when !highlight => Tx.alpha(mine ? palette.accent : Colors.white, mine ? .32 : (Tx.isDark ? .12 : .68)),
      _ => baseBubbleColor,
    };
    final bubbleBorder = ixReply
        ? Border.all(color: Tx.alpha(Tx.accent, Tx.isDark ? .30 : .22), width: 1)
        : switch (style) {
            'outline' => Border.all(color: mine ? palette.accent : Tx.borderStrong, width: 1.5),
            'glass' => Border.all(color: Colors.white.withAlpha(Tx.isDark ? 45 : 150), width: 1),
            _ => null,
          };
    final drawTail = style == 'classic' && !liquid && tailed && !bare && !ixMine && !ixReply;

    Widget column0;
    if (videoLayout) {
      Widget media(BuildContext context, Size size, Widget Function(BorderRadius) tile) {
        final hasTop = content.isNotEmpty;
        final inner = Radius.circular(style == 'sharp' ? 4 : 6);
        final tileRadius = BorderRadius.only(
          topLeft: hasTop ? inner : styledRadius.topLeft,
          topRight: hasTop ? inner : styledRadius.topRight,
          bottomLeft: mediaOnly ? styledRadius.bottomLeft : Radius.zero,
          bottomRight: mediaOnly ? styledRadius.bottomRight : Radius.zero,
        );
        return SizedBox(
          width: size.width,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            if (hasTop)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 5, 8, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: content),
              ),
            tile(tileRadius),
            if (!mediaOnly)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 9, 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  RichBody(text, onlyLinks: true, style: Tx.body(16, color: fg, height: ixReply ? 1.42 : 1.3), linkColor: bubbleLink),
                  if (showMeta) Padding(padding: const EdgeInsets.only(top: 2), child: Align(alignment: Alignment.centerRight, child: meta())),
                ]),
              ),
          ]),
        );
      }

      column0 = LayoutBuilder(builder: (context, box) {
        final room = box.maxWidth.isFinite ? box.maxWidth : 300.0;
        if (imageLayout) return ChatImage(message: m, room: room, allowSave: allowSave, builder: media);
        final size = chatVideoSize(chatVideoAspect(m), room.clamp(80.0, 300.0).toDouble());
        return media(context, size, (r) => ChatVideoTile(message: m, size: size, radius: r, onOpen: onVideo));
      });
    } else {
      column0 = Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: content);
    }

    Widget bubbleBox = AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      clipBehavior: videoLayout && !bare ? Clip.antiAlias : Clip.none,
      padding: bare || videoLayout
          ? EdgeInsets.zero
          : (mediaOnly
              ? const EdgeInsets.all(3)
              : (ixReply ? const EdgeInsets.symmetric(horizontal: 15, vertical: 11) : const EdgeInsets.fromLTRB(10, 6, 9, 6))),
      decoration: bare
          ? BoxDecoration(color: highlight ? Tx.alpha(palette.accent, .2) : Colors.transparent, borderRadius: styledRadius)
          : BoxDecoration(
              gradient: ixMine && !highlight
                  ? (liquid
                      ? LinearGradient(
                          begin: Tx.brand.begin,
                          end: Tx.brand.end,
                          colors: [for (final c in Tx.brand.colors) Tx.alpha(c, liquidAlpha)],
                        )
                      : Tx.brand)
                  : null,
              color: ixMine && !highlight ? null : bubbleColor,
              borderRadius: styledRadius,
              border: bubbleBorder,
              boxShadow: [
                if (liquid)
                  ...const <BoxShadow>[]
                else if (ixMine)
                  BoxShadow(color: Tx.alpha(Tx.brandColors.core, .32), blurRadius: 16, offset: const Offset(0, 6))
                else if (ixReply)
                  BoxShadow(color: Colors.black.withAlpha(Tx.isDark ? 36 : 14), blurRadius: 14, offset: const Offset(0, 4))
                else
                  BoxShadow(color: Colors.black.withAlpha(Tx.isDark ? 60 : 34), blurRadius: 1, offset: const Offset(0, 1)),
              ],
            ),
      child: column0,
    );
    if (liquid) {
      bubbleBox = LiquidGlassPane(
        borderRadius: styledRadius,
        backdrop: false,
        child: bubbleBox,
      );
    }
    if (overlayMeta || drawTail) {
      bubbleBox = Stack(clipBehavior: Clip.none, children: [
        if (drawTail)
          Positioned(
            bottom: 0,
            right: mine ? -6 : null,
            left: mine ? null : -6,
            child: CustomPaint(size: const Size(12, 15), painter: _TailPainter(color: bubbleColor, mine: mine)),
          ),
        bubbleBox,
        if (overlayMeta)
          Positioned(
            right: 8,
            bottom: 7,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: Colors.black.withAlpha(95), borderRadius: BorderRadius.circular(10)),
              child: meta(overlay: true),
            ),
          ),
      ]);
    }

    final bubble = GestureDetector(onLongPress: onLongPress, onDoubleTap: onDoubleTap, child: bubbleBox);

    final column = Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (bare) ...head,
      bubble,
      if (metaBelow)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: onWallpaper ? Colors.black.withAlpha(80) : (Tx.isDark ? Tx.surface3 : Colors.white),
              borderRadius: BorderRadius.circular(10),
            ),
            child: meta(color: onWallpaper ? Colors.white : Tx.muted),
          ),
        ),
      if (m.reactions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: _ReactionPill(message: m, onTap: onReactions ?? onLongPress)),
    ]);

    return Padding(
      padding: EdgeInsets.only(top: first ? 6 : 2, left: mine ? 0 : 6, right: mine ? 6 : 0),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine && avatarSlot)
            Padding(
              padding: EdgeInsets.only(right: 8, bottom: m.reactions.isNotEmpty ? 18 : 0),
              child: showAvatar && (isIx || m.sender != null)
                  ? (isIx
                      ? GestureDetector(onTap: onAvatarTap, child: const IxLogo(size: 28, circular: true))
                      : Avatar(user: m.sender!, size: 28, onTap: onAvatarTap))
                  : const SizedBox(width: 28),
            ),
          Flexible(
            child: Padding(
              padding: EdgeInsets.only(left: mine ? 56 : 0, right: mine ? 0 : 48),
              child: column,
            ),
          ),
        ],
      ),
    );
  }

  static Json _gifJson(Map<String, dynamic> g) => {'id': g['id'], 'kind': g['kind'], 'url': g['url'], 'width': g['w'], 'height': g['h'], 'title': g['title']};
}

/// Una palomita (enviado) o dos en cian (leído).
class _Ticks extends StatelessWidget {
  const _Ticks({required this.read, required this.color});

  final bool read;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = read ? Tx.cyan : color;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
      child: SizedBox(
        key: ValueKey(read),
        width: read ? 18 : 13,
        height: 12,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(left: 0, top: -1, child: Icon(CupertinoIcons.checkmark_alt, size: 14, color: c)),
          if (read) Positioned(left: 5, top: -1, child: Icon(CupertinoIcons.checkmark_alt, size: 14, color: c)),
        ]),
      ),
    );
  }
}

/// Colita de la última burbuja del grupo (estilo WhatsApp iOS).
class _TailPainter extends CustomPainter {
  _TailPainter({required this.color, required this.mine});

  final Color color;
  final bool mine;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(6, 0)
      ..quadraticBezierTo(6, h * .78, w, h)
      ..quadraticBezierTo(w * .45, h + .5, 0, h)
      ..close();
    if (!mine) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.color != color || old.mine != mine;
}

class _ChatPollCard extends StatelessWidget {
  const _ChatPollCard({required this.message, required this.poll, required this.mine, required this.palette, this.onVote});

  final Message message;
  final ChatPoll poll;
  final bool mine;
  final ChatPalette palette;
  final Future<void> Function(Message message, int option)? onVote;

  @override
  Widget build(BuildContext context) {
    final voted = poll.viewerVote != null;
    final fg = mine ? ChatPalette.outgoingForeground(palette) : ChatPalette.incomingForeground();
    final soft = fg.withAlpha(mine ? 200 : 255);
    return SizedBox(
      width: 240,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(poll.question, style: Tx.body(15, weight: FontWeight.w700, color: fg)),
        const SizedBox(height: 8),
        for (final o in poll.options) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: GestureDetector(
              onTap: voted || onVote == null ? null : () => onVote!(message, o.index),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(children: [
                  if (voted)
                    Positioned.fill(
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: (o.percent / 100).clamp(0.0, 1.0),
                        child: ColoredBox(color: mine ? Colors.white.withAlpha(45) : Tx.alpha(Tx.accent, .22)),
                      ),
                    ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      border: Border.all(color: mine ? Colors.white.withAlpha(55) : Tx.border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(children: [
                      Expanded(child: TxEmojiText(o.text, style: Tx.body(14, weight: FontWeight.w600, color: fg))),
                      if (voted) ...[
                        if (poll.viewerVote == o.index) Icon(CupertinoIcons.checkmark_alt, size: 14, color: soft),
                        const SizedBox(width: 6),
                        Text('${o.percent}%', style: Tx.body(12.5, color: soft)),
                      ],
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ],
        Text(
          poll.total == 1 ? tr('{n} voto', {'n': '1'}) : tr('{n} votos', {'n': '${poll.total}'}),
          style: Tx.body(12, color: soft),
        ),
      ]),
    );
  }
}

class _StoryRefRow extends StatelessWidget {
  const _StoryRefRow({required this.message, required this.story, required this.soft});

  final Message message;
  final StoryRef story;
  final Color soft;

  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (!story.expired && story.type == 'text')
          Container(width: 34, height: 50, decoration: BoxDecoration(gradient: Tx.storyBackground(story.background), borderRadius: BorderRadius.circular(8)))
        else if (!story.expired && story.mediaUrl != null && story.type == 'image')
          NetImage(story.mediaUrl, width: 34, height: 50, radius: 8)
        else
          Container(
            width: 34,
            height: 50,
            decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(8)),
            child: const Icon(CupertinoIcons.time, size: 14, color: Colors.white70),
          ),
        const SizedBox(width: 8),
        Flexible(
          child: TxEmojiText(
            story.expired
                ? tr('Historia no disponible')
                : message.isStoryReaction
                    ? (mine ? tr('Reaccionaste a su historia') : tr('Reaccionó a tu historia'))
                    : (mine ? tr('Respondiste a su historia') : tr('Respondió a tu historia')),
            style: Tx.body(12, color: soft),
          ),
        ),
      ]),
    );
  }
}

/// Reacciones como una pastilla bajo la burbuja (como Messenger).
class _ReactionPill extends StatefulWidget {
  const _ReactionPill({required this.message, required this.onTap});

  final Message message;
  final VoidCallback onTap;

  @override
  State<_ReactionPill> createState() => _ReactionPillState();
}

class _ReactionPillState extends State<_ReactionPill> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.22).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.22, end: 1.0).chain(CurveTween(curve: Curves.elasticOut)), weight: 60),
  ]).animate(_c);
  String _signature = '';

  @override
  void initState() {
    super.initState();
    _signature = _sig(widget.message);
  }

  @override
  void didUpdateWidget(covariant _ReactionPill old) {
    super.didUpdateWidget(old);
    final next = _sig(widget.message);
    if (next != _signature) {
      _signature = next;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static String _sig(Message m) => '${m.myReaction}|${m.reactions.map((r) => '${r.emoji}:${r.count}').join(';')}';

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final total = m.reactions.fold<int>(0, (a, r) => a + r.count);
    final sorted = [...m.reactions]..sort((a, b) => b.count.compareTo(a.count));
    final mine = m.myReaction;
    final top = sorted.take(3).toList();
    return Transform.translate(
      offset: const Offset(0, -6),
      child: GestureDetector(
        onTap: widget.onTap,
        child: ScaleTransition(
          scale: _scale,
          child: Container(
            margin: EdgeInsets.only(left: m.isMine ? 0 : 10, right: m.isMine ? 10 : 0),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: Tx.surface2,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Tx.bg, width: 2),
              boxShadow: mine != null ? [BoxShadow(color: Tx.alpha(Tx.accent, .18), blurRadius: 8, offset: const Offset(0, 2))] : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < top.length; i++)
                Padding(
                  padding: EdgeInsets.only(right: i < top.length - 1 ? 1 : 0),
                  child: _WiggleEmoji(key: ValueKey(top[i].emoji), emoji: top[i].emoji, selected: mine == top[i].emoji),
                ),
              if (total > 1) ...[const SizedBox(width: 4), Text('$total', style: Tx.body(11.5, weight: FontWeight.w600, color: Tx.muted))],
            ]),
          ),
        ),
      ),
    );
  }
}

class _WiggleEmoji extends StatefulWidget {
  const _WiggleEmoji({super.key, required this.emoji, this.selected = false});

  final String emoji;
  final bool selected;

  @override
  State<_WiggleEmoji> createState() => _WiggleEmojiState();
}

class _WiggleEmojiState extends State<_WiggleEmoji> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  late final Animation<double> _tilt = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: .14), weight: 25),
    TweenSequenceItem(tween: Tween(begin: .14, end: -.12), weight: 35),
    TweenSequenceItem(tween: Tween(begin: -.12, end: 0.0), weight: 40),
  ]).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _tilt,
      child: TwemojiEmoji(widget.emoji, size: widget.selected ? 17 : 15),
    );
  }
}

/// Foto o video de visualización única dentro del chat.
class _ViewOnceTile extends StatelessWidget {
  const _ViewOnceTile({required this.message, required this.mine, this.onTap});

  final Message message;
  final bool mine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final v = message.viewOnce!;
    final audio = message.fileIsAudio;
    final video = !audio && message.fileIsVideo;
    final kind = audio ? tr('Nota de voz') : (video ? tr('Video') : tr('Foto'));
    final opened = audio ? tr('Nota de voz escuchada') : (video ? tr('Video abierto') : tr('Foto abierta'));
    final seen = audio ? tr('Nota de voz escuchada') : (video ? tr('Video visto') : tr('Foto vista'));
    final fg = mine ? Colors.white : Tx.text;
    final String label;
    final IconData icon;
    if (mine) {
      label = v.views > 0 ? (v.opened ? opened : seen) : '$kind · ${tr(v.label)}';
      icon = v.views > 0 ? CupertinoIcons.eye_slash : (audio ? CupertinoIcons.mic : (v.seconds == null || v.seconds == 0 ? CupertinoIcons.eye : CupertinoIcons.timer));
    } else if (v.viewed || v.opened) {
      label = opened;
      icon = CupertinoIcons.eye_slash;
    } else {
      label = '$kind · ${tr(v.label)}';
      icon = audio ? CupertinoIcons.play_fill : (video ? CupertinoIcons.videocam : (v.seconds == null || v.seconds == 0 ? CupertinoIcons.eye : CupertinoIcons.timer));
    }
    final active = !mine && !v.viewed && !v.opened;
    return GestureDetector(
      onTap: active ? onTap : null,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: active ? fg : fg.withAlpha(110), width: 1.8, strokeAlign: BorderSide.strokeAlignInside),
          ),
          child: Icon(icon, size: 15, color: active ? fg : fg.withAlpha(150)),
        ),
        const SizedBox(width: 10),
        Text(label, style: Tx.body(15, weight: FontWeight.w600, color: active || mine ? fg : fg.withAlpha(160))),
      ]),
    );
  }
}

/// Foto cifrada: se descarga y descifra al mostrarla (queda en la caché del teléfono).
/// Tamaño de una foto en la burbuja, proporcional a la pantalla.
Size chatImageSize(double aspect, double room, Size screen) {
  final a = (aspect.isFinite && aspect > 0 ? aspect : 1.0).clamp(.5, 2.2).toDouble();
  final limit = math.max(80.0, math.min(room, math.min(340.0, screen.width * .72)));
  final maxHeight = math.max(200.0, math.min(420.0, screen.height * .46));
  var w = limit;
  var h = w / a;
  if (h > maxHeight) {
    w = math.max(math.min(limit, 200.0), maxHeight * a);
    h = math.min(w / a, maxHeight);
  }
  return Size(w, math.max(h, math.min(110.0, w)));
}

/// Foto de un chat, normal o cifrada: reserva su espacio, aparece con suavidad y permite reintentar.
class ChatImage extends StatefulWidget {
  const ChatImage({super.key, required this.message, required this.room, required this.builder, this.allowSave = true});

  final Message message;
  final double room;
  final bool allowSave;

  /// Coloca la foto dentro de la burbuja con el tamaño calculado.
  final Widget Function(BuildContext context, Size size, Widget Function(BorderRadius radius) image) builder;

  static final Map<String, double> _aspects = {};
  static final Map<String, File> _files = {};

  static bool shows(Message m) {
    if (m.deleted || m.viewOnce != null || m.video != null || m.voice != null) return false;
    final type = m.payload?.type;
    if (type == 'video' || type == 'voice') return false;
    return m.imageUrl != null || m.localPath != null || type == 'image';
  }

  @override
  State<ChatImage> createState() => _ChatImageState();
}

class _ChatImageState extends State<ChatImage> {
  File? _file;
  bool _failed = false;
  int _attempt = 0;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  Message get _m => widget.message;
  String get _key => _m.localPath ?? '${_m.conversationId}:${_m.mediaKey}:${_m.imageUrl ?? ''}';

  bool get _secure => _m.localPath == null && _m.imageUrl == null;

  double? get _known {
    final w = _m.imageWidth ?? 0, h = _m.imageHeight ?? 0;
    if (w > 0 && h > 0) return w / h;
    return _m.payload?.aspect ?? ChatImage._aspects[_key];
  }

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _measure();
  }

  @override
  void didUpdateWidget(ChatImage old) {
    super.didUpdateWidget(old);
    final o = old.message;
    if (o.mediaKey != _m.mediaKey || o.localPath != _m.localPath || o.imageUrl != _m.imageUrl) {
      _failed = false;
      _resolve();
      _measure();
    }
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _stop() {
    final l = _listener;
    if (l != null) _stream?.removeListener(l);
    _stream = null;
    _listener = null;
  }

  void _resolve() {
    final local = _m.localPath;
    final url = _m.imageUrl;
    if (local != null) {
      _file = File(local);
      return;
    }
    if (url != null && url.startsWith('file:')) {
      _file = File(Uri.parse(url).toFilePath(windows: Platform.isWindows));
      return;
    }
    if (!_secure) {
      _file = null;
      return;
    }
    final key = _key;
    _file = ChatImage._files[key];
    if (_file != null) return;
    ChatMedia.load(_m).then((file) {
      if (ChatImage._files.length > 300) ChatImage._files.remove(ChatImage._files.keys.first);
      ChatImage._files[key] = file;
      if (!mounted || key != _key) return;
      setState(() => _file = file);
      _measure();
    }, onError: (Object _) {
      if (mounted && key == _key) setState(() => _failed = true);
    });
  }

  ImageProvider? _provider() {
    final file = _file;
    final ImageProvider base;
    if (file != null) {
      base = FileImage(file);
    } else if (_m.imageUrl != null) {
      base = CachedNetworkImageProvider(_m.imageUrl!);
    } else {
      return null;
    }
    final px = (math.min(widget.room, 340.0) * MediaQuery.devicePixelRatioOf(context)).round().clamp(200, 1080);
    return ResizeImage(base, width: px, allowUpscaling: false);
  }

  void _measure() {
    _stop();
    if (_known != null) return;
    final provider = _provider();
    if (provider == null) return;
    final key = _key;
    final listener = ImageStreamListener((info, sync) {
      final w = info.image.width, h = info.image.height;
      info.dispose();
      if (w <= 0 || h <= 0) return;
      if (ChatImage._aspects.length > 500) ChatImage._aspects.remove(ChatImage._aspects.keys.first);
      ChatImage._aspects[key] = w / h;
      if (mounted && !sync) setState(() {});
      _stop();
    }, onError: (_, __) => _stop());
    _listener = listener;
    _stream = provider.resolve(createLocalImageConfiguration(context))..addListener(listener);
  }

  Future<void> _retry() async {
    final provider = _provider();
    await provider?.evict();
    final url = _m.imageUrl;
    if (url != null && url.startsWith('http')) await CachedNetworkImage.evictFromCache(url).catchError((_) => false);
    if (_secure) {
      ChatImage._files.remove(_key);
      await ChatMedia.evict(_m.conversationId, _m.id);
    }
    if (!mounted) return;
    setState(() {
      _failed = false;
      _attempt++;
      _resolve();
    });
    _measure();
  }

  void _open() {
    final file = _file;
    if (file != null && _secure) {
      pushFade(context, MediaViewer.file(file));
      return;
    }
    final src = file != null ? Uri.file(file.path).toString() : _m.imageUrl;
    if (src == null) return;
    pushFade(context, MediaViewer(media: [Media(type: 'image', url: src)], allowSave: widget.allowSave));
  }

  Widget _error() => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _retry,
        child: Container(
          color: Tx.surface3,
          alignment: Alignment.center,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(CupertinoIcons.arrow_clockwise, color: Tx.muted),
            const SizedBox(height: 6),
            Text(tr('Toca para reintentar'), style: Tx.body(12.5, color: Tx.muted)),
          ]),
        ),
      );

  Widget _placeholder() => ColoredBox(color: Tx.surface3, child: const Center(child: CupertinoActivityIndicator()));

  Widget _image(Size size, BorderRadius radius) {
    final m = _m;
    final provider = _provider();
    final still = Appearance.motionReduced(context);
    final progress = m.uploadProgress;
    Widget picture;
    if (_failed) {
      picture = _error();
    } else if (provider == null) {
      picture = _placeholder();
    } else {
      picture = GestureDetector(
        onTap: _open,
        child: Image(
          key: ValueKey('$_key#$_attempt'),
          image: provider,
          fit: BoxFit.cover,
          width: size.width,
          height: size.height,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, sync) {
            if (sync || still) return frame == null ? _placeholder() : child;
            return Stack(fit: StackFit.expand, children: [
              ColoredBox(color: Tx.surface3),
              AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                child: child,
              ),
            ]);
          },
          errorBuilder: (_, __, ___) => _error(),
        ),
      );
    }
    return Semantics(
      image: true,
      label: tr('Foto'),
      child: ClipRRect(
        borderRadius: radius,
        child: SizedBox.fromSize(
          size: size,
          child: Stack(fit: StackFit.expand, children: [
            picture,
            if (m.pending || m.failed)
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withAlpha(70),
                  child: Center(
                    child: Container(
                      width: 50,
                      height: 50,
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(color: Colors.black.withAlpha(130), shape: BoxShape.circle),
                      child: m.failed
                          ? const Icon(CupertinoIcons.exclamationmark, color: Colors.white, size: 22)
                          : CircularProgressIndicator(
                              value: progress == null || progress <= 0 ? null : progress.clamp(0.02, 1.0),
                              strokeWidth: 2.6,
                              color: Colors.white,
                              backgroundColor: Colors.white24,
                            ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = chatImageSize(_known ?? .8, widget.room, MediaQuery.sizeOf(context));
    return widget.builder(context, size, (radius) => _image(size, radius));
  }
}

class _SecureVoice extends StatefulWidget {
  const _SecureVoice({required this.message, required this.mine, required this.palette});

  final Message message;
  final bool mine;
  final ChatPalette palette;

  @override
  State<_SecureVoice> createState() => _SecureVoiceState();
}

class _SecureVoiceState extends State<_SecureVoice> {
  late Future<File> _file = ChatMedia.load(widget.message);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File>(
      future: _file,
      builder: (context, snap) {
        final file = snap.data;
        if (file != null) {
          return VoicePlayer(
            voice: VoiceNote(url: Uri.file(file.path).toString(), duration: widget.message.payload?.duration ?? 0),
            playKey: 'voice:${widget.message.id}',
            mine: widget.mine,
            palette: widget.palette,
          );
        }
        final fg = widget.mine ? ChatPalette.outgoingForeground(widget.palette) : ChatPalette.incomingForeground();
        return SizedBox(
          width: 200,
          height: 38,
          child: Row(children: [
            if (snap.hasError)
              IconButton(
                onPressed: () => setState(() => _file = ChatMedia.load(widget.message)),
                icon: Icon(CupertinoIcons.arrow_clockwise, color: fg, size: 18),
              )
            else
              const Padding(padding: EdgeInsets.all(10), child: CupertinoActivityIndicator()),
            Text(snap.hasError ? tr('No se pudo cargar') : tr('Nota de voz'), style: Tx.body(13, color: fg)),
          ]),
        );
      },
    );
  }
}

/// Reproductor de una nota de voz dentro de la burbuja (estilo WhatsApp iOS con 1x / 1.5x / 2x y seek en ondas).
class VoicePlayer extends StatelessWidget {
  const VoicePlayer({super.key, required this.voice, required this.playKey, required this.mine, required this.palette});

  final VoiceNote voice;
  final String playKey;
  final bool mine;
  final ChatPalette palette;

  Future<void> _toggle(BuildContext context) async {
    final song = Song(id: 0, title: tr('Nota de voz'), duration: voice.duration, audioUrl: voice.url);
    await songPlayer.toggle(playKey, song);
    if (songPlayer.currentKey == playKey && songPlayer.speed != 1.0) {
      await songPlayer.setSpeed(songPlayer.speed);
    }
    final error = songPlayer.error;
    if (error != null && songPlayer.currentKey == null && context.mounted) toast(context, error, error: true);
  }

  String _speedLabel(double s) => s == 1.5 ? '1.5×' : (s == 2.0 ? '2×' : '1×');

  @override
  Widget build(BuildContext context) {
    final fg = mine ? ChatPalette.outgoingForeground(palette) : ChatPalette.incomingForeground();
    final isLightOut = mine && ChatPalette.lightBubble(ChatPalette.outgoingBubble(palette));
    final accent = isLightOut ? palette.end : (mine ? Colors.white : Tx.accent);
    final playFill = mine
        ? (isLightOut ? Colors.white : Colors.white.withAlpha(36))
        : Tx.alpha(Tx.accent, .16);
    final playIcon = isLightOut ? palette.end : (mine ? Colors.white : Tx.accent);
    final pillBg = mine
        ? (isLightOut ? Colors.black.withAlpha(18) : Colors.white.withAlpha(36))
        : (Tx.isDark ? Colors.white.withAlpha(22) : Colors.black.withAlpha(16));

    return SizedBox(
      width: 238,
      child: ListenableBuilder(
        listenable: songPlayer,
        builder: (context, _) {
          final active = songPlayer.currentKey == playKey;
          final playing = songPlayer.isPlaying(playKey);
          final loading = songPlayer.isLoading(playKey);
          final speed = songPlayer.speed;
          return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            GestureDetector(
              onTap: () => _toggle(context),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(shape: BoxShape.circle, color: playFill),
                child: loading
                    ? Padding(padding: const EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2, color: playIcon))
                    : Icon(playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, color: playIcon, size: 18),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StreamBuilder<Duration>(
                stream: active ? songPlayer.position : null,
                builder: (context, snap) {
                  final totalMs = (songPlayer.duration?.inMilliseconds ?? voice.duration * 1000).toDouble();
                  final posMs = active ? (snap.data?.inMilliseconds ?? 0).toDouble() : 0.0;
                  final progress = totalMs <= 0 ? 0.0 : (posMs / totalMs).clamp(0.0, 1.0).toDouble();
                  void seekAt(double dx, double width) {
                    if (!active || width <= 0 || totalMs <= 0) return;
                    final f = (dx / width).clamp(0.0, 1.0);
                    songPlayer.seek(Duration(milliseconds: (totalMs * f).round()));
                  }

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LayoutBuilder(
                        builder: (_, box) => GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => seekAt(d.localPosition.dx, box.maxWidth),
                          onHorizontalDragUpdate: (d) => seekAt(d.localPosition.dx, box.maxWidth),
                          child: SizedBox(
                            height: 28,
                            width: double.infinity,
                            child: CustomPaint(
                              painter: _WavePainter(progress, accent, fg.withAlpha(80), voice.duration + playKey.length, showThumb: active || progress > 0),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(children: [
                        Text(
                          clock(active && posMs > 0 ? posMs / 1000 : voice.duration),
                          style: Tx.body(11.5, weight: FontWeight.w600, color: fg.withAlpha(190)),
                        ),
                        const Spacer(),
                        _SpeedPill(label: _speedLabel(speed), fast: speed > 1.0, fg: fg, idleBg: pillBg),
                      ]),
                    ],
                  );
                },
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// Pastilla de velocidad (1× → 1.5× → 2×): rebote con resorte, número que sube, onda expansiva y degradado de marca.
class _SpeedPill extends StatefulWidget {
  const _SpeedPill({required this.label, required this.fast, required this.fg, required this.idleBg});

  final String label;
  final bool fast;
  final Color fg;
  final Color idleBg;

  @override
  State<_SpeedPill> createState() => _SpeedPillState();
}

class _SpeedPillState extends State<_SpeedPill> with TickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final AnimationController _ring = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: .82).chain(CurveTween(curve: Curves.easeOut)), weight: 25),
    TweenSequenceItem(tween: Tween(begin: .82, end: 1.0).chain(CurveTween(curve: Curves.elasticOut)), weight: 75),
  ]).animate(_pop);

  @override
  void dispose() {
    _pop.dispose();
    _ring.dispose();
    super.dispose();
  }

  void _tap() {
    HapticFeedback.selectionClick();
    _pop.forward(from: 0);
    _ring.forward(from: 0);
    songPlayer.cycleSpeed();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return GestureDetector(
      onTap: _tap,
      behavior: HitTestBehavior.opaque,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        if (!reduce)
          AnimatedBuilder(
            animation: _ring,
            builder: (_, __) {
              if (_ring.value == 0 || _ring.value == 1) return const SizedBox.shrink();
              final t = Curves.easeOutCubic.transform(_ring.value);
              return IgnorePointer(
                child: Transform.scale(
                  scale: 1 + t * .9,
                  child: Container(
                    width: 38,
                    height: 20,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Tx.alpha(Tx.brandColors.mid, (1 - t) * .7), width: 2 * (1 - t) + .5),
                    ),
                  ),
                ),
              );
            },
          ),
        ScaleTransition(
          scale: reduce ? const AlwaysStoppedAnimation(1.0) : _scale,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minWidth: 34),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
            decoration: BoxDecoration(
              gradient: widget.fast ? Tx.brand : null,
              color: widget.fast ? null : widget.idleBg,
              borderRadius: BorderRadius.circular(11),
              boxShadow: widget.fast ? [BoxShadow(color: Tx.alpha(Tx.purple, .35), blurRadius: 10, offset: const Offset(0, 3))] : null,
            ),
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: reduce ? 120 : 260),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) => reduce
                  ? FadeTransition(opacity: anim, child: child)
                  : FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(begin: const Offset(0, .6), end: Offset.zero).animate(anim),
                        child: child,
                      ),
                    ),
              child: Text(
                widget.label,
                key: ValueKey(widget.label),
                textAlign: TextAlign.center,
                style: Tx.body(11, weight: FontWeight.w800, color: widget.fast ? Colors.white : widget.fg),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.progress, this.activeColor, this.inactiveColor, this.seed, {this.showThumb = false});

  final double progress;
  final Color activeColor;
  final Color inactiveColor;
  final int seed;
  final bool showThumb;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 30;
    final gap = size.width / bars;
    for (var i = 0; i < bars; i++) {
      final h = (((i * 7 + seed) * 31) % 17 + 4) / 21 * (size.height - 6);
      final paint = Paint()
        ..color = i / bars <= progress ? activeColor : inactiveColor
        ..strokeWidth = 2.3
        ..strokeCap = StrokeCap.round;
      final x = i * gap + gap / 2;
      canvas.drawLine(Offset(x, (size.height - h) / 2), Offset(x, (size.height + h) / 2), paint);
    }
    if (showThumb) {
      final tx = (progress * size.width).clamp(4.5, size.width - 4.5);
      canvas.drawCircle(Offset(tx, size.height / 2), 4.5, Paint()..color = activeColor);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.progress != progress || old.activeColor != activeColor || old.inactiveColor != inactiveColor || old.showThumb != showThumb;
}

/// Publicación o reel compartido: al tocarlo se abre (los reels en Reels). Si ya no se puede ver, lo dice.
class _SharedPostCard extends StatefulWidget {
  const _SharedPostCard({required this.card, required this.mine});

  final SharedPostRef card;
  final bool mine;

  @override
  State<_SharedPostCard> createState() => _SharedPostCardState();
}

class _SharedPostCardState extends State<_SharedPostCard> {
  bool _opening = false;

  Future<void> _open() async {
    final card = widget.card;
    if (!card.available) {
      toast(context, tr('Esta publicación ya no está disponible.'), error: true);
      return;
    }
    if (!card.isReel) {
      openPost(context, card.id);
      return;
    }
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final post = Post.fromJson((await api.get('posts/${card.id}')).map);
      if (mounted) await openReels(context, start: post);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _opening = false);
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final mine = widget.mine;
    final fg = mine ? Colors.white : Tx.text;
    final soft = mine ? Colors.white.withAlpha(200) : Tx.muted;
    if (!card.available) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(CupertinoIcons.eye_slash, size: 14, color: soft),
        const SizedBox(width: 6),
        Flexible(child: Text(tr('Esta publicación ya no está disponible.'), style: Tx.body(14, color: soft).copyWith(fontStyle: FontStyle.italic))),
      ]);
    }
    final user = card.user;
    final showThumb = card.thumbUrl != null && !card.isAdult;
    return GestureDetector(
      onTap: _open,
      child: SizedBox(
        width: 230,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (user != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(children: [
                Avatar(user: user, size: 22),
                const SizedBox(width: 7),
                Expanded(child: EmojiText(user.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, weight: FontWeight.w600, color: fg))),
                if (card.isReel) ...[
                  Icon(CupertinoIcons.film, size: 13, color: soft),
                  const SizedBox(width: 3),
                  Text('Reel', style: Tx.body(12, weight: FontWeight.w600, color: soft)),
                ],
              ]),
            ),
          if (showThumb || card.isThread)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: card.isReel ? 9 / 14 : (card.isThread ? 4 / 3 : 1),
                child: Stack(fit: StackFit.expand, children: [
                  if (showThumb)
                    NetImage(card.thumbUrl, fit: BoxFit.cover)
                  else
                    DecoratedBox(
                      decoration: BoxDecoration(gradient: Tx.storyBackground(card.background)),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: TxEmojiText(card.body, maxLines: 5, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                              style: Tx.body(15, weight: FontWeight.w700, color: Colors.white)),
                        ),
                      ),
                    ),
                  if (card.isReel)
                    Center(
                      child: _opening
                          ? const CupertinoActivityIndicator(color: Colors.white)
                          : Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(color: Colors.black.withAlpha(110), shape: BoxShape.circle),
                              child: const Icon(CupertinoIcons.play_fill, color: Colors.white, size: 22),
                            ),
                    ),
                  if (card.mediaCount > 1 && !card.isReel)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Icon(CupertinoIcons.square_stack_fill, size: 18, color: Colors.white.withAlpha(230)),
                    ),
                ]),
              ),
            ),
          if (card.body.isNotEmpty && !(card.isThread && !showThumb))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: TxEmojiText(card.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: Tx.body(13.5, color: fg, height: 1.3)),
            ),
          if (!showThumb && !card.isThread && card.body.isEmpty)
            Text(card.isReel ? tr('Ver reel') : tr('Ver publicación'), style: Tx.body(13, weight: FontWeight.w600, color: mine ? Colors.white : Tx.accent)),
        ]),
      ),
    );
  }
}

/// Tarjeta de una ubicación enviada; al tocarla se abre en la app de mapas.
class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.location, required this.mine, this.onTap});

  final MessageLocation location;
  final bool mine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = mine ? Colors.white : Tx.text;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 230,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Container(
            height: 96,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0EA5E9), Color(0xFF10B981)]),
            ),
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _GridPainter())),
              const Center(child: Icon(CupertinoIcons.location_solid, color: Colors.white, size: 38)),
            ]),
          ),
          const SizedBox(height: 8),
          TxEmojiText(location.name ?? tr('Ubicación'), maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(14.5, weight: FontWeight.w600, color: fg)),
          const SizedBox(height: 2),
          Text('${location.lat.toStringAsFixed(5)}, ${location.lng.toStringAsFixed(5)}',
              style: Tx.body(12, color: mine ? Colors.white.withAlpha(200) : Tx.muted)),
          const SizedBox(height: 4),
          Text(tr('Abrir en Mapas'), style: Tx.body(13, weight: FontWeight.w600, color: mine ? Colors.white : Tx.accent)),
        ]),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withAlpha(45)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 18) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += 18) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => false;
}

/// Aviso centrado dentro del chat (p. ej. «activó los mensajes temporales»).
/// Aviso al comienzo de un chat cifrado (como WhatsApp). Toca para ver el código de seguridad.
class EncryptedChatNotice extends StatelessWidget {
  const EncryptedChatNotice({super.key, this.onTap, this.group = false});

  final VoidCallback? onTap;
  final bool group;

  @override
  Widget build(BuildContext context) {
    final ink = Tx.isDark ? const Color(0xFFFCD34D) : const Color(0xFF8A5A00);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 24),
      child: Center(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 330),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Tx.isDark ? Tx.alpha(Tx.warning, .14) : const Color(0xFFFFF4CC),
              borderRadius: BorderRadius.circular(Tx.radiusMd),
              border: Border.all(color: Tx.alpha(Tx.warning, Tx.isDark ? .28 : .35)),
            ),
            child: Text.rich(
              TextSpan(children: [
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(padding: const EdgeInsets.only(right: 5), child: Icon(CupertinoIcons.lock_fill, size: 12, color: ink)),
                ),
                TextSpan(
                  text: group
                      ? tr('Los mensajes y archivos de este grupo están cifrados de extremo a extremo. ')
                      : tr('Los mensajes y archivos de este chat están cifrados de extremo a extremo. '),
                ),
                if (onTap != null) TextSpan(text: tr('Toca para más información.'), style: Tx.body(12.5, weight: FontWeight.w700, color: ink)),
              ]),
              textAlign: TextAlign.center,
              style: Tx.body(12.5, color: ink, height: 1.38),
            ),
          ),
        ),
      ),
    );
  }
}

class SystemNote extends StatelessWidget {
  const SystemNote({super.key, required this.text, required this.onWallpaper, this.code, this.onEncryptedTap, this.group = false});

  final String text;
  final bool onWallpaper;
  final String? code;
  final VoidCallback? onEncryptedTap;
  final bool group;

  @override
  Widget build(BuildContext context) {
    final t = text.toLowerCase();
    final c = (code ?? '').toLowerCase();
    final missedCall = c.startsWith('call:') || t.contains('llamada perdida');
    final lock = !missedCall && (t.contains('cifrad') || t.contains('código de seguridad') || t.contains('encrypt') || t.contains('security code'));
    final icon = missedCall
        ? CupertinoIcons.phone_arrow_down_left
        : lock
            ? CupertinoIcons.lock_fill
            : CupertinoIcons.info_circle;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 28),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 13, color: onWallpaper ? Colors.white70 : (missedCall ? Tx.danger : Tx.subtle)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(text, textAlign: TextAlign.center, style: Tx.body(12.5, color: onWallpaper ? Colors.white : Tx.subtle, height: 1.35)),
        ),
      ]),
    );
  }
}

/// Emoji (o el botón «+») de la barra de reacciones.
class ReactionOption extends StatefulWidget {
  const ReactionOption({super.key, this.emoji, this.icon, this.selected = false, required this.onTap});

  final String? emoji;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<ReactionOption> createState() => _ReactionOptionState();
}

class _ReactionOptionState extends State<ReactionOption> with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), lowerBound: 0.85, upperBound: 1.15);

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  Future<void> _tap() async {
    HapticFeedback.selectionClick();
    _press.value = 1.0;
    await _press.forward();
    await _press.reverse();
    if (mounted) widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _tap,
      child: AnimatedBuilder(
        animation: _press,
        builder: (_, __) => Transform.scale(
          scale: _press.value.clamp(0.85, 1.15),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 42,
            height: 42,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.selected ? Tx.alpha(Tx.isDark ? Colors.white : Colors.black, .1) : (widget.emoji == null ? Tx.alpha(Tx.isDark ? Colors.white : Colors.black, .06) : Colors.transparent),
            ),
            child: widget.emoji != null ? TwemojiEmoji(widget.emoji!, size: 28) : Icon(widget.icon, color: Tx.muted, size: 20),
          ),
        ),
      ),
    );
  }
}

/// Deslizar una burbuja hacia la derecha para responderla.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({super.key, required this.child, required this.onReply, this.enabled = true});

  final Widget child;
  final VoidCallback onReply;
  final bool enabled;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> {
  double _dx = 0;
  bool _fired = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return GestureDetector(
      onHorizontalDragUpdate: (d) {
        final next = (_dx + d.delta.dx).clamp(0.0, 80.0);
        if (next >= 56 && !_fired) {
          _fired = true;
          HapticFeedback.lightImpact();
        }
        setState(() => _dx = next);
      },
      onHorizontalDragEnd: (_) {
        if (_fired) widget.onReply();
        setState(() {
          _dx = 0;
          _fired = false;
        });
      },
      onHorizontalDragCancel: () => setState(() {
        _dx = 0;
        _fired = false;
      }),
      child: Stack(alignment: Alignment.centerLeft, children: [
        if (_dx > 4)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Opacity(
              opacity: (_dx / 56).clamp(0.0, 1.0),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: Tx.surface3, shape: BoxShape.circle),
                child: Icon(CupertinoIcons.reply, size: 16, color: Tx.text),
              ),
            ),
          ),
        AnimatedContainer(
          duration: Duration(milliseconds: _dx == 0 ? 180 : 0),
          transform: Matrix4.translationValues(_dx, 0, 0),
          child: widget.child,
        ),
      ]),
    );
  }
}
