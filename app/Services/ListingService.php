<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Core\ActionError;
use Trevix\Models\Community;
use Trevix\Models\PostListing;

/** Publicaciones de producto en comunidades de ventas. */
final class ListingService
{
    /** @return array<string, mixed> */
    public static function parseInput(array $input): array
    {
        $listing = is_array($input['listing'] ?? null) ? $input['listing'] : $input;
        $title = trim((string) ($listing['title'] ?? ''));
        $category = trim((string) ($listing['product_category'] ?? $listing['category'] ?? ''));
        $price = (float) ($listing['price'] ?? $listing['price_amount'] ?? 0);
        $priceCents = max(0, (int) round($price * 100));
        if ($priceCents === 0 && isset($listing['price_cents'])) {
            $priceCents = max(0, (int) $listing['price_cents']);
        }
        $contactType = (string) ($listing['contact_type'] ?? 'message');
        if (!in_array($contactType, PostListing::CONTACT_TYPES, true)) {
            $contactType = 'message';
        }
        $contactValue = trim((string) ($listing['contact_value'] ?? ''));
        $locName = trim((string) ($listing['location_name'] ?? ''));
        $lat = isset($listing['location_lat']) ? (float) $listing['location_lat'] : null;
        $lng = isset($listing['location_lng']) ? (float) $listing['location_lng'] : null;
        return [
            'title'            => $title,
            'product_category' => $category,
            'price_cents'      => $priceCents,
            'currency'         => strtoupper(substr((string) ($listing['currency'] ?? 'COP'), 0, 3)) ?: 'COP',
            'contact_type'     => $contactType,
            'contact_value'    => $contactValue !== '' ? $contactValue : null,
            'location_name'    => $locName !== '' ? $locName : null,
            'location_lat'     => $lat,
            'location_lng'     => $lng,
        ];
    }

    /** @param array<string, mixed> $data */
    public static function validate(array $community, array $data): array
    {
        if (($community['kind'] ?? 'club') !== 'sales') {
            throw new ActionError('Esta comunidad no admite productos.', 403);
        }
        $errors = [];
        if ($data['title'] === '' || mb_strlen($data['title']) > 120) {
            $errors['listing.title'] = 'El título del producto debe tener entre 1 y 120 caracteres.';
        }
        if (!in_array($data['product_category'], PostListing::PRODUCT_CATEGORIES, true)) {
            $errors['listing.product_category'] = 'Elige una categoría de producto.';
        }
        if ($data['price_cents'] < 1) {
            $errors['listing.price'] = 'Indica un precio mayor a cero.';
        }
        if ($data['contact_type'] === 'whatsapp' && ($data['contact_value'] === null || $data['contact_value'] === '')) {
            $errors['listing.contact_value'] = 'Indica un número de WhatsApp.';
        }
        if ($data['contact_type'] === 'phone' && ($data['contact_value'] === null || $data['contact_value'] === '')) {
            $errors['listing.contact_value'] = 'Indica un teléfono de contacto.';
        }
        return $errors;
    }

    public static function attach(int $postId, array $data): void
    {
        PostListing::upsert($postId, $data);
    }
}