import 'package:flutter/widgets.dart';

/// 🌟 Comprehensive Animated Emoji Registry for WhatsApp / Telegram Style Animations
/// High-priority essentials load locally (0ms offline), while extended emojis stream from Cloudflare R2 CDN.
class AnimatedEmojiRegistry {
  AnimatedEmojiRegistry._();

  static final RegExp _skinToneRegex = RegExp(r'[\u{1F3FB}-\u{1F3FF}]', unicode: true);
  static final RegExp _variationRegex = RegExp(r'[\uFE0E\uFE0F]');

  /// Master Map of Unicode Emojis to Assets / Cloudflare R2 URLs
  static final Map<String, String> _map = {
    '😿': 'assets/stickers/cute_cat/cat_crying.webp',
    '😸': 'assets/stickers/cute_cat/cat_grinning.webp',
    '😺': 'assets/stickers/cute_cat/cat_grinning.webp',
    '😻': 'assets/stickers/cute_cat/cat_heart_eyes.webp',
    '😽': 'assets/stickers/cute_cat/cat_kissing.webp',
    '😾': 'assets/stickers/cute_cat/cat_pouting.webp',
    '🙀': 'assets/stickers/cute_cat/cat_shocked.webp',
    '😹': 'assets/stickers/cute_cat/cat_tears_joy.webp',
    '🐱': 'assets/stickers/cute_cat/cute_kitty.webp',
    '🙉': 'assets/stickers/cute_cat/monkey_hear_no_evil.webp',
    '🙈': 'assets/stickers/cute_cat/monkey_see_no_evil.webp',
    '🙊': 'assets/stickers/cute_cat/monkey_speak_no_evil.webp',
    '🦄': 'assets/stickers/cute_cat/unicorn.webp',
    '💐': 'assets/stickers/love/bouquet.webp',
    '😍': 'assets/stickers/love/heart_eyes.webp',
    '❤️‍🔥': 'assets/stickers/love/heart_on_fire.webp',
    '😘': 'assets/stickers/love/kissing_heart.webp',
    '😚': 'assets/stickers/love/kissing_heart.webp',
    '❤️': 'assets/stickers/love/red_heart.webp',
    '❤': 'assets/stickers/love/red_heart.webp',
    '🌹': 'assets/stickers/love/rose.webp',
    '🥰': 'assets/stickers/love/smiling_hearts.webp',
    '💖': 'assets/stickers/love/sparkling_heart.webp',
    '💕': 'assets/stickers/love/two_hearts.webp',
    '🤗': 'assets/stickers/love/warm_hug.webp',
    '👑': 'assets/stickers/moods/crown.webp',
    '🤤': 'assets/stickers/moods/drooling_face.webp',
    '😭': 'assets/stickers/moods/loudly_crying.webp',
    '🫠': 'assets/stickers/moods/melting_face.webp',
    '🤑': 'assets/stickers/moods/money_face.webp',
    '🫡': 'assets/stickers/moods/saluting_face.webp',
    '😱': 'assets/stickers/moods/screaming.webp',
    '🤫': 'assets/stickers/moods/shushing_face.webp',
    '😏': 'assets/stickers/moods/smirking_face.webp',
    '🤔': 'assets/stickers/moods/thinking_face.webp',
    '🏆': 'assets/stickers/moods/trophy.webp',
    '🤪': 'assets/stickers/moods/zany_face.webp',
    '💣': 'assets/stickers/reactions/bomb.webp',
    '👏': 'assets/stickers/reactions/clapping.webp',
    '🔥': 'assets/stickers/reactions/fire.webp',
    '💯': 'assets/stickers/reactions/hundred_points.webp',
    '🤯': 'assets/stickers/reactions/mind_blown.webp',
    '🎉': 'assets/stickers/reactions/party_popper.webp',
    '🥳': 'assets/stickers/reactions/partying_face.webp',
    '🚀': 'assets/stickers/reactions/rocket.webp',
    '😂': 'assets/stickers/reactions/rofl.webp',
    '🤣': 'assets/stickers/reactions/rofl.webp',
    '🤩': 'assets/stickers/reactions/star_eyes.webp',
    '😎': 'assets/stickers/reactions/sunglasses.webp',
    '👍': 'assets/stickers/reactions/thumbs_up.webp',
    '🌈': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f308.webp',
    '🌚': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f31a.webp',
    '🌛': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f31b.webp',
    '🌜': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f31c.webp',
    '🌝': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f31d.webp',
    '🌞': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f31e.webp',
    '🌟': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f31f.webp',
    '🍔': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f354.webp',
    '🍕': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f355.webp',
    '🍻': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f37b.webp',
    '🎁': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f381.webp',
    '🎂': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f382.webp',
    '🎊': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f38a.webp',
    '👀': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f440.webp',
    '👁️': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f441_fe0f.webp',
    '👂': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f442.webp',
    '👃': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f443.webp',
    '👆': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f446.webp',
    '👇': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f447.webp',
    '👈': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f448.webp',
    '👉': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f449.webp',
    '👊': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f44a.webp',
    '👋': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f44b.webp',
    '👌': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f44c.webp',
    '👎': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f44e.webp',
    '👐': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f450.webp',
    '👣': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f463.webp',
    '👹': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f479.webp',
    '👻': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f47b.webp',
    '👽': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f47d.webp',
    '👾': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f47e.webp',
    '👿': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f47f.webp',
    '💀': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f480.webp',
    '💅': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f485.webp',
    '💋': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f48b.webp',
    '💌': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f48c.webp',
    '💓': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f493.webp',
    '💔': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f494.webp',
    '💗': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f497.webp',
    '💘': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f498.webp',
    '💙': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f499.webp',
    '💚': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f49a.webp',
    '💛': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f49b.webp',
    '💜': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f49c.webp',
    '💝': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f49d.webp',
    '💞': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f49e.webp',
    '💟': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f49f.webp',
    '💥': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f4a5.webp',
    '💩': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f4a9.webp',
    '💪': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f4aa.webp',
    '🕳️': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f573_fe0f.webp',
    '🖐️': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f590_fe0f.webp',
    '🖕': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f595.webp',
    '🖖': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f596.webp',
    '🖤': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f5a4.webp',
    '🗣️': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f5e3_fe0f.webp',
    '😀': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f600.webp',
    '😁': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f601.webp',
    '😃': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f603.webp',
    '😄': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f604.webp',
    '😅': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f605.webp',
    '😆': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f606.webp',
    '😇': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f607.webp',
    '😈': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f608.webp',
    '😉': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f609.webp',
    '😊': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f60a.webp',
    '😋': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f60b.webp',
    '😌': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f60c.webp',
    '😐': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f610.webp',
    '😑': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f611.webp',
    '😒': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f612.webp',
    '😓': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f613.webp',
    '😔': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f614.webp',
    '😕': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f615.webp',
    '😖': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f616.webp',
    '😗': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f617.webp',
    '😙': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f619.webp',
    '😛': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f61b.webp',
    '😜': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f61c.webp',
    '😝': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f61d.webp',
    '😞': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f61e.webp',
    '😟': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f61f.webp',
    '😠': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f620.webp',
    '😡': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f621.webp',
    '😢': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f622.webp',
    '😣': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f623.webp',
    '😤': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f624.webp',
    '😥': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f625.webp',
    '😦': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f626.webp',
    '😧': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f627.webp',
    '😨': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f628.webp',
    '😩': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f629.webp',
    '😪': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f62a.webp',
    '😫': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f62b.webp',
    '😬': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f62c.webp',
    '😮': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f62e.webp',
    '😮‍💨': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f62e_200d_1f4a8.webp',
    '😯': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f62f.webp',
    '😰': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f630.webp',
    '😲': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f632.webp',
    '😳': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f633.webp',
    '😴': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f634.webp',
    '😵': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f635.webp',
    '😵‍💫': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f635_200d_1f4ab.webp',
    '😶': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f636.webp',
    '😶‍🌫️': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f636_200d_1f32b_fe0f.webp',
    '😷': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f637.webp',
    '😼': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f63c.webp',
    '🙁': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f641.webp',
    '🙂': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f642.webp',
    '🙂‍↔️': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f642_200d_2194_fe0f.webp',
    '🙂‍↕️': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f642_200d_2195_fe0f.webp',
    '🙃': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f643.webp',
    '🙄': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f644.webp',
    '🙌': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f64c.webp',
    '🙏': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f64f.webp',
    '🤌': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f90c.webp',
    '🤍': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f90d.webp',
    '🤎': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f90e.webp',
    '🤏': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f90f.webp',
    '🤐': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f910.webp',
    '🤒': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f912.webp',
    '🤓': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f913.webp',
    '🤕': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f915.webp',
    '🤖': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f916.webp',
    '🤘': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f918.webp',
    '🤙': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f919.webp',
    '🤚': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f91a.webp',
    '🤛': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f91b.webp',
    '🤜': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f91c.webp',
    '🤝': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f91d.webp',
    '🤞': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f91e.webp',
    '🤟': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f91f.webp',
    '🤠': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f920.webp',
    '🤡': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f921.webp',
    '🤢': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f922.webp',
    '🤥': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f925.webp',
    '🤧': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f927.webp',
    '🤨': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f928.webp',
    '🤬': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f92c.webp',
    '🤭': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f92d.webp',
    '🤮': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f92e.webp',
    '🤲': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f932.webp',
    '🤳': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f933.webp',
    '🥂': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f942.webp',
    '🥱': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f971.webp',
    '🥲': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f972.webp',
    '🥴': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f974.webp',
    '🥵': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f975.webp',
    '🥶': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f976.webp',
    '🥸': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f978.webp',
    '🥹': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f979.webp',
    '🥺': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f97a.webp',
    '🦠': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f9a0.webp',
    '🦴': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f9b4.webp',
    '🦵': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f9b5.webp',
    '🦶': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f9b6.webp',
    '🦻': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f9bb.webp',
    '🦾': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f9be.webp',
    '🦿': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f9bf.webp',
    '🧐': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f9d0.webp',
    '🧠': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f9e0.webp',
    '🧡': 'https://cnevoz.surify.online/api/media/stickers/emojis/1f9e1.webp',
    '🩵': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fa75.webp',
    '🩶': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fa76.webp',
    '🩷': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fa77.webp',
    '🩸': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fa78.webp',
    '🫀': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fac0.webp',
    '🫂': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fac2.webp',
    '🫆': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fac6.webp',
    '🫢': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fae2.webp',
    '🫣': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fae3.webp',
    '🫤': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fae4.webp',
    '🫥': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fae5.webp',
    '🫦': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fae6.webp',
    '🫨': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fae8.webp',
    '🫩': 'https://cnevoz.surify.online/api/media/stickers/emojis/1fae9.webp',
    '🫪': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faea.webp',
    '🫯': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faef.webp',
    '🫰': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faf0.webp',
    '🫱': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faf1.webp',
    '🫲': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faf2.webp',
    '🫳': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faf3.webp',
    '🫴': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faf4.webp',
    '🫵': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faf5.webp',
    '🫶': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faf6.webp',
    '🫷': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faf7.webp',
    '🫸': 'https://cnevoz.surify.online/api/media/stickers/emojis/1faf8.webp',
    '☃️': 'https://cnevoz.surify.online/api/media/stickers/emojis/2603_fe0f.webp',
    '☝️': 'https://cnevoz.surify.online/api/media/stickers/emojis/261d_fe0f.webp',
    '☹️': 'https://cnevoz.surify.online/api/media/stickers/emojis/2639_fe0f.webp',
    '☺️': 'https://cnevoz.surify.online/api/media/stickers/emojis/263a_fe0f.webp',
    '♥️': 'https://cnevoz.surify.online/api/media/stickers/emojis/2665_fe0f.webp',
    '⚡': 'https://cnevoz.surify.online/api/media/stickers/emojis/26a1.webp',
    '⛄': 'https://cnevoz.surify.online/api/media/stickers/emojis/26c4.webp',
    '✅': 'https://cnevoz.surify.online/api/media/stickers/emojis/2705.webp',
    '✊': 'https://cnevoz.surify.online/api/media/stickers/emojis/270a.webp',
    '✋': 'https://cnevoz.surify.online/api/media/stickers/emojis/270b.webp',
    '✌️': 'https://cnevoz.surify.online/api/media/stickers/emojis/270c_fe0f.webp',
    '✍️': 'https://cnevoz.surify.online/api/media/stickers/emojis/270d_fe0f.webp',
    '✨': 'https://cnevoz.surify.online/api/media/stickers/emojis/2728.webp',
    '❌': 'https://cnevoz.surify.online/api/media/stickers/emojis/274c.webp',
    '❣️': 'https://cnevoz.surify.online/api/media/stickers/emojis/2763_fe0f.webp',
    '❤️‍🩹': 'https://cnevoz.surify.online/api/media/stickers/emojis/2764_fe0f_200d_1fa79.webp',
    '⭐': 'https://cnevoz.surify.online/api/media/stickers/emojis/2b50.webp',
  };

  /// Pre-normalized lookup map for instant O(1) matching without variation selectors
  static final Map<String, String> _normalizedMap = _buildNormalizedMap();

  static Map<String, String> _buildNormalizedMap() {
    final result = <String, String>{};
    for (final entry in _map.entries) {
      final clean = entry.key
          .replaceAll(_variationRegex, '')
          .replaceAll(_skinToneRegex, '');
      result[clean] = entry.value;
      result[entry.key] = entry.value;
    }
    return result;
  }

  /// Get animated sticker asset/URL path for a single emoji string, or null if none exists.
  static String? getAnimatedAsset(String? text) {
    if (text == null) return null;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    // 1. Direct O(1) match
    if (_map.containsKey(trimmed)) {
      return _map[trimmed];
    }

    // 2. Normalized match (without variation selector or skin tones)
    final clean = trimmed
        .replaceAll(_variationRegex, '')
        .replaceAll(_skinToneRegex, '');
    if (_normalizedMap.containsKey(clean)) {
      return _normalizedMap[clean];
    }

    return null;
  }

  /// Returns true if the message is eligible to be rendered as an animated emoji
  static bool isAnimatedEmoji(String? text) {
    return getAnimatedAsset(text) != null;
  }

  static final RegExp _emojiPattern = RegExp(
    r'(\u00a9|\u00ae|[\u2000-\u3300]|[\u{1F000}-\u{1FAFF}])',
    unicode: true,
  );

  /// Returns the number of emojis if the message consists ONLY of 1, 2, or 3 emojis (no words/letters/digits).
  /// Returns 0 otherwise.
  static int getOnlyEmojiCount(String? text) {
    if (text == null) return 0;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 0;

    final chars = trimmed.characters;
    if (chars.isEmpty || chars.length > 3) return 0;

    for (final char in chars) {
      if (!_emojiPattern.hasMatch(char)) {
        return 0;
      }
    }

    return chars.length;
  }
}
