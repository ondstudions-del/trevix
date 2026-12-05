<?php
declare(strict_types=1);

namespace Trevix\Services;

/**
 * Metadatos SEO / Open Graph para páginas públicas (compartir en WhatsApp, Telegram, Google).
 */
final class Seo
{
    public static function clip(string $text, int $max = 180): string
    {
        $text = trim(preg_replace('/\s+/u', ' ', strip_tags($text)) ?? '');
        if ($text === '') {
            return '';
        }
        if (mb_strlen($text) <= $max) {
            return $text;
        }
        return mb_substr($text, 0, $max - 1) . '…';
    }

    public static function absoluteMedia(?string $path): ?string
    {
        if ($path === null || trim($path) === '') {
            return null;
        }
        $path = trim($path);
        if (preg_match('#^https?://#i', $path)) {
            return $path;
        }
        return absolute_url(ltrim(str_replace('\\', '/', $path), '/'));
    }

    /** @return array{title:string,description:string,ogImage:?string,canonical:string,robots:string,ogType:string,jsonLd:?array} */
    public static function post(array $post): array
    {
        $name = (string) ($post['user']['display_name'] ?? 'TREVIX');
        $body = self::clip((string) ($post['body'] ?? ''));
        $isReel = ($post['format'] ?? '') === 'reel';
        $ogImage = null;
        foreach ($post['media'] ?? [] as $media) {
            $type = (string) ($media['type'] ?? 'image');
            $path = $type !== 'video'
                ? (string) ($media['src'] ?? '')
                : (string) ($media['poster'] ?? $media['src'] ?? '');
            $ogImage = self::absoluteMedia($path !== '' ? $path : null);
            if ($ogImage !== null) {
                break;
            }
        }
        if ($ogImage === null) {
            $ogImage = self::absoluteMedia($post['user']['avatar_path'] ?? null);
        }
        $id = (int) ($post['id'] ?? 0);
        $canonical = absolute_url('post.php', ['id' => $id]);
        $title = $isReel
            ? t('Reel de {name} en TREVIX', ['name' => $name])
            : t('{name} en TREVIX', ['name' => $name]);
        $description = $body !== ''
            ? $body
            : ($isReel
                ? t('{name} compartió un reel en TREVIX.', ['name' => $name])
                : t('{name} compartió una publicación en TREVIX.', ['name' => $name]));

        $jsonLd = [
            '@context' => 'https://schema.org',
            '@type'    => $isReel ? 'VideoObject' : 'SocialMediaPosting',
            'headline' => $title,
            'description' => $description,
            'url' => $canonical,
            'datePublished' => $post['created_at'] ?? null,
            'author' => [
                '@type' => 'Person',
                'name'  => $name,
                'url'   => absolute_url('profile.php', ['u' => $post['user']['username'] ?? '']),
            ],
        ];
        if ($ogImage !== null) {
            $jsonLd[$isReel ? 'thumbnailUrl' : 'image'] = $ogImage;
        }

        return [
            'title'       => $title,
            'description' => $description,
            'ogImage'     => $ogImage,
            'canonical'   => $canonical,
            'robots'      => 'index,follow,max-image-preview:large',
            'ogType'      => $isReel ? 'video.other' : 'article',
            'jsonLd'      => $jsonLd,
        ];
    }

    /** @return array{title:string,description:string,ogImage:?string,canonical:string,robots:string,ogType:string,jsonLd:?array} */
    public static function profile(array $profile, bool $indexable): array
    {
        $name = (string) ($profile['display_name'] ?? '');
        $username = (string) ($profile['username'] ?? '');
        $bio = self::clip((string) ($profile['bio'] ?? ''), 200);
        $canonical = absolute_url('profile.php', ['u' => $username]);
        $description = $bio !== ''
            ? $bio
            : t('Perfil de {name} (@{username}) en TREVIX. Conecta. Comparte. Descubre.', [
                'name' => $name, 'username' => $username,
            ]);
        $ogImage = self::absoluteMedia($profile['avatar_path'] ?? null)
            ?? self::absoluteMedia($profile['cover_path'] ?? null);

        $jsonLd = [
            '@context' => 'https://schema.org',
            '@type'    => 'ProfilePage',
            'mainEntity' => [
                '@type' => 'Person',
                'name'  => $name,
                'alternateName' => '@' . $username,
                'url'   => $canonical,
                'description' => $description,
            ],
        ];
        if ($ogImage !== null) {
            $jsonLd['mainEntity']['image'] = $ogImage;
        }

        return [
            'title'       => $name . ' (@' . $username . ') · TREVIX',
            'description' => $description,
            'ogImage'     => $ogImage,
            'canonical'   => $canonical,
            'robots'      => $indexable ? 'index,follow,max-image-preview:large' : 'noindex,follow',
            'ogType'      => 'profile',
            'jsonLd'      => $indexable ? $jsonLd : null,
        ];
    }

    /** @return array{title:string,description:string,ogImage:?string,canonical:string,robots:string,ogType:string,jsonLd:?array} */
    public static function community(array $community, bool $canView): array
    {
        $name = (string) ($community['name'] ?? '');
        $slug = (string) ($community['slug'] ?? '');
        $desc = self::clip((string) ($community['description'] ?? ''), 200);
        $canonical = absolute_url('community.php', ['c' => $slug]);
        $description = $desc !== ''
            ? $desc
            : t('Comunidad {name} en TREVIX.', ['name' => $name]);
        $ogImage = self::absoluteMedia($community['avatar_path'] ?? null)
            ?? self::absoluteMedia($community['cover_path'] ?? null);
        $public = ($community['visibility'] ?? '') === 'public';

        $jsonLd = [
            '@context' => 'https://schema.org',
            '@type'    => 'Organization',
            'name'     => $name,
            'url'      => $canonical,
            'description' => $description,
        ];
        if ($ogImage !== null) {
            $jsonLd['logo'] = $ogImage;
            $jsonLd['image'] = $ogImage;
        }

        return [
            'title'       => $name . ' · ' . t('Comunidades') . ' · TREVIX',
            'description' => $description,
            'ogImage'     => $ogImage,
            'canonical'   => $canonical,
            'robots'      => ($public && $canView) ? 'index,follow,max-image-preview:large' : 'noindex,follow',
            'ogType'      => 'website',
            'jsonLd'      => ($public && $canView) ? $jsonLd : null,
        ];
    }

    /** @return array{title:string,description:string,ogImage:?string,canonical:string,robots:string,ogType:string,jsonLd:?array} */
    public static function song(array $song): array
    {
        $title = (string) ($song['title'] ?? t('Canción'));
        $artist = (string) ($song['artist']['display_name'] ?? $song['artist']['username'] ?? 'TREVIX');
        $canonical = absolute_url('music.php', ['id' => (int) ($song['id'] ?? 0)]);
        $genre = (string) ($song['genre_label'] ?? $song['genre'] ?? '');
        $description = self::clip(
            $genre !== ''
                ? t('{title} de {artist} · {genre} en la biblioteca de TREVIX.', [
                    'title' => $title, 'artist' => $artist, 'genre' => $genre,
                ])
                : t('{title} de {artist} en la biblioteca de TREVIX.', [
                    'title' => $title, 'artist' => $artist,
                ]),
            200
        );
        $ogImage = self::absoluteMedia($song['cover'] ?? $song['cover_path'] ?? null);

        $jsonLd = [
            '@context' => 'https://schema.org',
            '@type'    => 'MusicRecording',
            'name'     => $title,
            'url'      => $canonical,
            'byArtist' => ['@type' => 'Person', 'name' => $artist],
        ];
        if ($ogImage !== null) {
            $jsonLd['image'] = $ogImage;
        }

        return [
            'title'       => $title . ' · ' . $artist . ' · TREVIX',
            'description' => $description,
            'ogImage'     => $ogImage,
            'canonical'   => $canonical,
            'robots'      => 'index,follow,max-image-preview:large',
            'ogType'      => 'music.song',
            'jsonLd'      => $jsonLd,
        ];
    }
}