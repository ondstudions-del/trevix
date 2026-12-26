<?php
declare(strict_types=1);

namespace Trevix\Core;

use PDO;
use Throwable;

/**
 * Conexión PDO perezosa: solo se abre la primera vez que un modelo la necesita,
 * así las páginas públicas no dependen de MySQL.
 */
final class Database
{
    private static ?PDO $pdo = null;

    public static function connection(): PDO
    {
        if (self::$pdo instanceof PDO) {
            return self::$pdo;
        }

        $c = Config::get('database');
        $dsn = sprintf('mysql:host=%s;port=%d;dbname=%s;charset=%s', $c['host'], $c['port'], $c['name'], $c['charset']);
        $socket = (string) (ini_get('pdo_mysql.default_socket') ?: '/var/lib/mysql/mysql.sock');
        if (in_array($c['host'], ['127.0.0.1', 'localhost'], true) && @file_exists($socket)) {
            $dsn = sprintf('mysql:unix_socket=%s;dbname=%s;charset=%s', $socket, $c['name'], $c['charset']);
        }
        $options = [
            PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES   => false,
            PDO::ATTR_STRINGIFY_FETCHES  => false,
            // Los procesos lsphp atienden muchas peticiones seguidas: reutilizar la conexión evita abrir una por
            // cada consulta de la app (el sondeo de contadores/chat superaba el límite del hosting).
            PDO::ATTR_PERSISTENT         => PHP_SAPI !== 'cli',
        ];

        // El hosting rechaza («[2002] Operation not permitted») más de 20 conexiones nuevas por segundo de la
        // cuenta: un solo reintento, pasado ese segundo y con desfase aleatorio para no volver todos a la vez.
        try {
            self::$pdo = new PDO($dsn, $c['user'], $c['password'], $options);
        } catch (\PDOException $e) {
            if (!str_contains($e->getMessage(), '[2002]')) {
                throw $e;
            }
            usleep(random_int(900000, 1400000));
            self::$pdo = new PDO($dsn, $c['user'], $c['password'], $options);
        }

        $stmt = self::$pdo->prepare('SET time_zone = ?');
        $stmt->execute([date('P')]);

        return self::$pdo;
    }

    /**
     * Tras una espera larga (p. ej. una llamada a una API externa), MySQL puede haber cerrado la conexión por
     * inactividad: si no responde, la descarta para que la siguiente consulta abra una nueva.
     */
    public static function ensureAlive(): void
    {
        if (!self::$pdo instanceof PDO || self::$pdo->inTransaction()) {
            return;
        }
        try {
            @self::$pdo->query('SELECT 1');
        } catch (Throwable) {
            self::$pdo = null;
        }
    }

    /** Si ya hay una transacción abierta, el callback se ejecuta dentro de ella. */
    public static function transaction(callable $callback): mixed
    {
        $pdo = self::connection();
        if ($pdo->inTransaction()) {
            return $callback($pdo);
        }
        $pdo->beginTransaction();
        try {
            $result = $callback($pdo);
            $pdo->commit();
            return $result;
        } catch (Throwable $e) {
            $pdo->rollBack();
            throw $e;
        }
    }
}
