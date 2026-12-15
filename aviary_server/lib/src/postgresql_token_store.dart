import 'dart:convert';
import 'dart:math';

import 'package:bcrypt/bcrypt.dart';
import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';

import 'postgresql_connection.dart';
import 'token_store.dart';

class PostgreSqlTokenStore implements TokenStore {
  final Connection _db;
  final Future<void> _ready;

  Future<void> get ready => _ready;

  PostgreSqlTokenStore(this._db) : _ready = _ensureSchema(_db);

  static Future<void> _ensureSchema(Connection db) async {
    await db.query(r'''
      DO $$
      BEGIN
        IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role') THEN
          CREATE TYPE user_role AS ENUM ('admin', 'developer', 'customer', 'client');
        ELSE
          BEGIN
            ALTER TYPE user_role ADD VALUE IF NOT EXISTS 'customer';
          EXCEPTION
            WHEN duplicate_object THEN NULL;
          END;
        END IF;
      END $$;
    ''');

    await db.query('''
      CREATE TABLE IF NOT EXISTS users (
        id BIGSERIAL PRIMARY KEY,
        username TEXT NOT NULL UNIQUE,
        email TEXT NOT NULL UNIQUE,
        password_hash TEXT,
        role user_role NOT NULL DEFAULT 'customer',
        is_disabled BOOLEAN NOT NULL DEFAULT FALSE,
        disabled_at TIMESTAMPTZ,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await db.query(
      'ALTER TABLE users ADD COLUMN IF NOT EXISTS password_hash TEXT',
    );

    await db.query('''
      CREATE TABLE IF NOT EXISTS sessions (
        id TEXT PRIMARY KEY,
        user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        expires_at TIMESTAMPTZ NOT NULL
      )
    ''');
    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_sessions_user_id ON sessions(user_id)',
    );
    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_sessions_expires_at ON sessions(expires_at)',
    );

    await db.query('''
      CREATE TABLE IF NOT EXISTS tokens (
        id BIGSERIAL PRIMARY KEY,
        user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        token_prefix TEXT NOT NULL UNIQUE,
        token_hash TEXT NOT NULL,
        can_download BOOLEAN NOT NULL DEFAULT TRUE,
        can_publish BOOLEAN NOT NULL DEFAULT FALSE,
        expires_at TIMESTAMPTZ,
        revoked BOOLEAN NOT NULL DEFAULT FALSE,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        last_used_at TIMESTAMPTZ,
        CHECK (can_download OR can_publish)
      )
    ''');

    await db.query('''
      CREATE TABLE IF NOT EXISTS download_logs (
        id BIGSERIAL PRIMARY KEY,
        user_id BIGINT REFERENCES users(id) ON DELETE SET NULL,
        token_id BIGINT REFERENCES tokens(id) ON DELETE SET NULL,
        package_name TEXT NOT NULL,
        package_version TEXT,
        downloaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        client_ip INET,
        user_agent TEXT,
        success BOOLEAN NOT NULL DEFAULT TRUE
      )
    ''');

    await db.query('CREATE INDEX IF NOT EXISTS idx_users_role ON users(role)');
    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_users_is_disabled ON users(is_disabled)',
    );

    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_tokens_user_id ON tokens(user_id)',
    );
    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_tokens_active_lookup ON tokens(token_prefix, revoked, expires_at)',
    );

    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_download_logs_user_downloaded_at ON download_logs(user_id, downloaded_at DESC)',
    );
    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_download_logs_token_id ON download_logs(token_id)',
    );
    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_download_logs_package_version ON download_logs(package_name, package_version)',
    );
    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_download_logs_downloaded_at ON download_logs(downloaded_at DESC)',
    );

    await db.query('''
      CREATE TABLE IF NOT EXISTS customer_subscriptions (
        id BIGSERIAL PRIMARY KEY,
        user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        package_name TEXT NOT NULL,
        tier TEXT NOT NULL DEFAULT 'enterprise',
        status TEXT NOT NULL DEFAULT 'active',
        starts_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        expires_at TIMESTAMPTZ,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        CONSTRAINT uq_customer_package UNIQUE(user_id, package_name)
      )
    ''');

    await db.query('''
      CREATE TABLE IF NOT EXISTS access_requests (
        id BIGSERIAL PRIMARY KEY,
        user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        package_name TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        notes TEXT,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');

    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_subscriptions_user_id ON customer_subscriptions(user_id)',
    );
    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_subscriptions_lookup ON customer_subscriptions(user_id, package_name, status, expires_at)',
    );
    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_subscriptions_package ON customer_subscriptions(package_name)',
    );
    await db.query(
      'CREATE INDEX IF NOT EXISTS idx_access_requests_pending ON access_requests(status, created_at DESC)',
    );
    await db.runTx((ctx) async {
      await ctx.query('LOCK TABLE access_requests IN SHARE ROW EXCLUSIVE MODE');
      await ctx.query('''
        WITH ranked AS (
          SELECT id,
                 ROW_NUMBER() OVER (
                   PARTITION BY user_id, package_name
                   ORDER BY created_at DESC, id DESC
                 ) AS rn
          FROM access_requests
          WHERE status = 'pending'
        )
        UPDATE access_requests ar
        SET status = 'declined', updated_at = NOW()
        FROM ranked r
        WHERE ar.id = r.id AND r.rn > 1
      ''');
      await ctx.query(
        "CREATE UNIQUE INDEX IF NOT EXISTS idx_access_requests_unique_pending ON access_requests(user_id, package_name) WHERE status = 'pending'",
      );
    });

    await db.query(r'''
      CREATE OR REPLACE FUNCTION revoke_tokens_on_user_disable()
      RETURNS TRIGGER AS $$
      BEGIN
        IF NEW.is_disabled = TRUE AND (OLD.is_disabled IS DISTINCT FROM TRUE) THEN
          NEW.disabled_at := COALESCE(NEW.disabled_at, NOW());

          UPDATE tokens
          SET revoked = TRUE
          WHERE user_id = NEW.id
            AND revoked = FALSE;
        END IF;

        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;
    ''');

    await db.query(
      'DROP TRIGGER IF EXISTS trg_revoke_tokens_on_user_disable ON users',
    );
    await db.query('''
      CREATE TRIGGER trg_revoke_tokens_on_user_disable
      BEFORE UPDATE OF is_disabled ON users
      FOR EACH ROW
      EXECUTE FUNCTION revoke_tokens_on_user_disable()
    ''');
  }

  @override
  Future<UserRecord?> authenticateUser({
    required String email,
    required String password,
  }) async {
    await _ready;

    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || password.isEmpty) {
      return null;
    }

    final rows = await _db.query(
      '''
      SELECT id, email, role::text, is_disabled, password_hash, created_at, updated_at
      FROM users
      WHERE email = @email
      LIMIT 1
      ''',
      substitutionValues: {'email': normalizedEmail},
    );
    if (rows.isEmpty) return null;

    final row = rows.first;
    final isDisabled = row[3] as bool;
    final passwordHash = row[4] as String?;
    if (isDisabled || passwordHash == null || passwordHash.isEmpty) {
      return null;
    }
    if (!BCrypt.checkpw(password, passwordHash)) {
      return null;
    }

    return UserRecord(
      id: (row[0] as num).toInt(),
      email: row[1] as String,
      role: row[2] as String,
      isDisabled: isDisabled,
      disabledAt: null,
      createdAt: _toRequiredIsoString(row[5]),
      updatedAt: _toRequiredIsoString(row[6]),
    );
  }

  @override
  Future<UserRecord?> findUserByEmail(String email) async {
    await _ready;
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty) {
      return null;
    }

    final rows = await _db.query(
      '''
      SELECT id, email, role::text, is_disabled, created_at, updated_at
      FROM users
      WHERE email = @email
      LIMIT 1
      ''',
      substitutionValues: {'email': normalizedEmail},
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return UserRecord(
      id: (row[0] as num).toInt(),
      email: row[1] as String,
      role: row[2] as String,
      isDisabled: row[3] as bool,
      disabledAt: null,
      createdAt: _toRequiredIsoString(row[4]),
      updatedAt: _toRequiredIsoString(row[5]),
    );
  }

  @override
  Future<UserRecord?> findUserById(int userId) async {
    await _ready;
    final rows = await _db.query(
      '''
      SELECT id, email, role::text, is_disabled, disabled_at, created_at, updated_at
      FROM users
      WHERE id = @id
      LIMIT 1
      ''',
      substitutionValues: {'id': userId},
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return UserRecord(
      id: (row[0] as num).toInt(),
      email: row[1] as String,
      role: row[2] as String,
      isDisabled: row[3] as bool,
      disabledAt: _toIsoString(row[4]),
      createdAt: _toRequiredIsoString(row[5]),
      updatedAt: _toRequiredIsoString(row[6]),
    );
  }

  @override
  Future<List<UserRecord>> listUsers() async {
    await _ready;
    final rows = await _db.query('''
      SELECT id, email, role::text, is_disabled, disabled_at, created_at, updated_at
      FROM users
      ORDER BY id DESC
    ''');
    return rows
        .map(
          (row) => UserRecord(
            id: (row[0] as num).toInt(),
            email: row[1] as String,
            role: row[2] as String,
            isDisabled: row[3] as bool,
            disabledAt: _toIsoString(row[4]),
            createdAt: _toRequiredIsoString(row[5]),
            updatedAt: _toRequiredIsoString(row[6]),
          ),
        )
        .toList();
  }

  @override
  Future<bool> disableUser(int userId) async {
    await _ready;
    final rows = await _db.query(
      '''
      UPDATE users
      SET is_disabled = TRUE,
          disabled_at = NOW(),
          updated_at = NOW()
      WHERE id = @id
        AND is_disabled = FALSE
      RETURNING id
      ''',
      substitutionValues: {'id': userId},
    );
    if (rows.isNotEmpty) {
      await deleteUserSessions(userId);
      return true;
    }
    return false;
  }

  @override
  Future<bool> enableUser(int userId) async {
    await _ready;
    final rows = await _db.query(
      '''
      UPDATE users
      SET is_disabled = FALSE,
          disabled_at = NULL,
          updated_at = NOW()
      WHERE id = @id
        AND is_disabled = TRUE
      RETURNING id
      ''',
      substitutionValues: {'id': userId},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<SessionRecord> createSession(int userId, {Duration? ttl}) async {
    await _ready;
    final duration = ttl ?? const Duration(days: 30);
    final expiresAt = DateTime.now().toUtc().add(duration);
    final sessionId = _generateSessionId();

    final userRows = await _db.query(
      '''
      SELECT email, role::text, is_disabled FROM users WHERE id = @id LIMIT 1
      ''',
      substitutionValues: {'id': userId},
    );
    if (userRows.isEmpty) {
      throw ArgumentError('User not found: $userId');
    }
    final isUserDisabled = userRows.first[2] as bool;
    if (isUserDisabled) {
      throw StateError('Cannot create session for disabled user');
    }

    final rows = await _db.query(
      '''
      INSERT INTO sessions (id, user_id, expires_at)
      VALUES (@id, @user_id, @expires_at)
      RETURNING id, user_id, created_at, expires_at
      ''',
      substitutionValues: {
        'id': sessionId,
        'user_id': userId,
        'expires_at': expiresAt,
      },
    );

    final row = rows.first;
    return SessionRecord(
      id: row[0] as String,
      userId: (row[1] as num).toInt(),
      email: userRows.first[0] as String,
      role: userRows.first[1] as String,
      createdAt: (row[2] as DateTime).toUtc(),
      expiresAt: (row[3] as DateTime).toUtc(),
    );
  }

  @override
  Future<SessionRecord?> findSession(String sessionId) async {
    await _ready;
    final normalized = sessionId.trim();
    if (normalized.isEmpty) return null;

    final rows = await _db.query(
      '''
      SELECT s.id, s.user_id, u.email, u.role::text, s.created_at, s.expires_at
      FROM sessions s
      INNER JOIN users u ON u.id = s.user_id
      WHERE s.id = @id
        AND s.expires_at > NOW()
        AND u.is_disabled = FALSE
      LIMIT 1
      ''',
      substitutionValues: {'id': normalized},
    );
    if (rows.isEmpty) return null;

    final row = rows.first;
    return SessionRecord(
      id: row[0] as String,
      userId: (row[1] as num).toInt(),
      email: row[2] as String,
      role: row[3] as String,
      createdAt: (row[4] as DateTime).toUtc(),
      expiresAt: (row[5] as DateTime).toUtc(),
    );
  }

  @override
  Future<bool> deleteSession(String sessionId) async {
    await _ready;
    final rows = await _db.query(
      '''
      DELETE FROM sessions
      WHERE id = @id
      RETURNING id
      ''',
      substitutionValues: {'id': sessionId.trim()},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<int> deleteUserSessions(int userId) async {
    await _ready;
    final rows = await _db.query(
      '''
      DELETE FROM sessions
      WHERE user_id = @user_id
      RETURNING id
      ''',
      substitutionValues: {'user_id': userId},
    );
    return rows.length;
  }

  @override
  Future<UserRecord> createUser({
    required String email,
    required String password,
    required String role,
  }) async {
    await _ready;

    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty) {
      throw ArgumentError('email is required');
    }

    final normalizedPassword = password.trim();
    if (normalizedPassword.isEmpty) {
      throw ArgumentError('password is required');
    }

    final normalizedRole = role.trim().toLowerCase();
    if (!_validRoles.contains(normalizedRole)) {
      throw ArgumentError('invalid role: $role');
    }

    final rows = await _db.query(
      '''
      INSERT INTO users (username, email, password_hash, role)
      VALUES (@username, @email, @password_hash, @role::user_role)
      ON CONFLICT (email)
      DO UPDATE SET
        username = EXCLUDED.username,
        password_hash = EXCLUDED.password_hash,
        role = EXCLUDED.role,
        is_disabled = FALSE,
        disabled_at = NULL,
        updated_at = NOW()
      RETURNING id, email, role::text, is_disabled, created_at, updated_at
      ''',
      substitutionValues: {
        'username': normalizedEmail,
        'email': normalizedEmail,
        'password_hash': _hashPasswordBcrypt(normalizedPassword),
        'role': normalizedRole,
      },
    );

    final row = rows.first;
    return UserRecord(
      id: (row[0] as num).toInt(),
      email: row[1] as String,
      role: row[2] as String,
      isDisabled: row[3] as bool,
      disabledAt: null,
      createdAt: _toRequiredIsoString(row[4]),
      updatedAt: _toRequiredIsoString(row[5]),
    );
  }

  @override
  Future<TokenValidationRecord?> validateToken(String token) async {
    await _ready;
    final normalized = token.trim();
    final prefix = _extractPrefix(normalized);
    if (prefix == null) return null;

    final rows = await _db.query(
      '''
      SELECT t.id, t.user_id, u.username, t.token_hash,
             (u.role IN ('admin', 'developer') OR t.can_download),
             (u.role IN ('admin', 'developer'))
      FROM tokens t
      INNER JOIN users u ON u.id = t.user_id
      WHERE t.token_prefix = @token_prefix
        AND t.revoked = FALSE
        AND (t.expires_at IS NULL OR t.expires_at > NOW())
        AND u.is_disabled = FALSE
      LIMIT 1
      ''',
      substitutionValues: {'token_prefix': prefix},
    );

    if (rows.isEmpty) return null;

    final row = rows.first;
    final storedHash = row[3] as String;
    final actualHash = _sha256Hex(normalized);
    if (!_constantTimeEquals(storedHash, actualHash)) {
      return null;
    }

    return TokenValidationRecord(
      tokenId: (row[0] as num).toInt(),
      userId: (row[1] as num).toInt(),
      ownerName: row[2] as String,
      canDownload: row[4] as bool,
      canPublish: row[5] as bool,
    );
  }

  @override
  Future<void> markTokenUsed({required int tokenId}) async {
    await _ready;
    await _db.query(
      '''
      UPDATE tokens
      SET last_used_at = NOW()
      WHERE id = @id
      ''',
      substitutionValues: {'id': tokenId},
    );
  }

  @override
  Future<void> logDownload({
    required int tokenId,
    required int userId,
    required String packageName,
    required String version,
    required String? ipAddress,
    bool success = true,
  }) async {
    await _ready;
    await _db.query(
      '''
      INSERT INTO download_logs (user_id, token_id, package_name, package_version, client_ip, success)
      VALUES (@user_id, @token_id, @package_name, @package_version, @client_ip, @success)
      ''',
      substitutionValues: {
        'user_id': userId,
        'token_id': tokenId,
        'package_name': packageName,
        'package_version': version,
        'client_ip': ipAddress,
        'success': success,
      },
    );
  }

  @override
  Future<ApiKeyRecord> createToken({
    required String ownerName,
    required String name,
    String? expiresAt,
    bool canDownload = true,
    bool canPublish = false,
  }) async {
    await _ready;

    if (!canDownload && !canPublish) {
      throw ArgumentError('token must have at least one permission');
    }

    final normalizedOwner = ownerName.trim().toLowerCase();
    final userRows = await _db.query(
      '''
      SELECT id, username
      FROM users
      WHERE email = @owner OR username = @owner
      LIMIT 1
      ''',
      substitutionValues: {'owner': normalizedOwner},
    );
    if (userRows.isEmpty) {
      throw ArgumentError('User not found: $ownerName');
    }
    final userId = (userRows.first[0] as num).toInt();
    final owner = userRows.first[1] as String;

    final rawToken = _generateToken();
    final tokenName = name.trim().isEmpty
        ? 'token-${DateTime.now().toUtc().millisecondsSinceEpoch}'
        : name.trim();
    final row = await _storeTokenRecord(
      token: rawToken,
      userId: userId,
      canDownload: canDownload,
      canPublish: canPublish,
      expiresAt: _parseTimestamp(expiresAt),
      name: tokenName,
    );
    return ApiKeyRecord(
      id: (row[0] as num).toInt(),
      name: row[2] as String,
      token: rawToken,
      userId: (row[1] as num).toInt(),
      ownerName: owner,
      status: (row[6] as bool) ? 'revoked' : 'active',
      canDownload: row[4] as bool,
      canPublish: row[5] as bool,
      revoked: row[6] as bool,
      createdAt: _toRequiredIsoString(row[7]),
      expiresAt: _toIsoString(row[8]),
      lastUsedAt: _toIsoString(row[9]),
    );
  }

  Future<ResultRow> _storeTokenRecord({
    required String token,
    required int userId,
    required bool canDownload,
    required bool canPublish,
    required DateTime? expiresAt,
    required String name,
  }) async {
    final prefix = _extractPrefix(token);
    if (prefix == null) {
      throw ArgumentError('invalid token format');
    }

    final rows = await _db.query(
      '''
      INSERT INTO tokens (
        user_id,
        name,
        token_prefix,
        token_hash,
        can_download,
        can_publish,
        expires_at,
        revoked
      )
      VALUES (
        @user_id,
        @name,
        @token_prefix,
        @token_hash,
        @can_download,
        @can_publish,
        @expires_at,
        FALSE
      )
      RETURNING id, user_id, name, token_prefix, can_download, can_publish, revoked, created_at, expires_at, last_used_at
      ''',
      substitutionValues: {
        'user_id': userId,
        'name': name,
        'token_prefix': prefix,
        'token_hash': _sha256Hex(token),
        'can_download': canDownload,
        'can_publish': canPublish,
        'expires_at': expiresAt,
      },
    );
    return rows.first;
  }

  @override
  Future<List<ApiKeyRecord>> listTokens({String? ownerName}) async {
    await _ready;

    final rows = ownerName == null
        ? await _db.query('''
            SELECT t.id, t.name, t.user_id, u.username, t.token_prefix, t.can_download, t.can_publish, t.revoked, t.created_at, t.expires_at, t.last_used_at
            FROM tokens t
            INNER JOIN users u ON u.id = t.user_id
            ORDER BY t.id DESC
            ''')
        : await _db.query(
            '''
            SELECT t.id, t.name, t.user_id, u.username, t.token_prefix, t.can_download, t.can_publish, t.revoked, t.created_at, t.expires_at, t.last_used_at
            FROM tokens t
            INNER JOIN users u ON u.id = t.user_id
            WHERE u.username = @owner_name
            ORDER BY t.id DESC
            ''',
            substitutionValues: {'owner_name': ownerName},
          );

    return rows.map((row) {
      final revoked = row[7] as bool;
      return ApiKeyRecord(
        id: (row[0] as num).toInt(),
        name: row[1] as String,
        userId: (row[2] as num).toInt(),
        ownerName: row[3] as String,
        token: '${row[4]}_***',
        status: revoked ? 'revoked' : 'active',
        canDownload: row[5] as bool,
        canPublish: row[6] as bool,
        revoked: revoked,
        createdAt: _toRequiredIsoString(row[8]),
        expiresAt: _toIsoString(row[9]),
        lastUsedAt: _toIsoString(row[10]),
      );
    }).toList();
  }

  @override
  Future<bool> revokeToken({required int id, String? ownerName}) async {
    await _ready;

    final rows = ownerName == null
        ? await _db.query(
            '''
            UPDATE tokens t
            SET revoked = TRUE
            WHERE t.id = @id
            RETURNING t.id
            ''',
            substitutionValues: {'id': id},
          )
        : await _db.query(
            '''
            UPDATE tokens t
            SET revoked = TRUE
            FROM users u
            WHERE t.id = @id
              AND t.user_id = u.id
              AND u.username = @owner_name
            RETURNING t.id
            ''',
            substitutionValues: {'id': id, 'owner_name': ownerName},
          );

    return rows.isNotEmpty;
  }

  @override
  Future<List<DownloadRecord>> listDownloads({
    String? ownerName,
    int limit = 100,
  }) async {
    await _ready;
    final safeLimit = limit < 1 ? 1 : (limit > 500 ? 500 : limit);

    final rows = ownerName == null
        ? await _db.query(
            '''
            SELECT d.id, d.token_id, d.user_id, t.token_prefix, d.package_name, COALESCE(d.package_version, ''), d.downloaded_at, d.client_ip::text
            FROM download_logs d
            LEFT JOIN tokens t ON t.id = d.token_id
            ORDER BY d.id DESC
            LIMIT @limit
            ''',
            substitutionValues: {'limit': safeLimit},
          )
        : await _db.query(
            '''
            SELECT d.id, d.token_id, d.user_id, t.token_prefix, d.package_name, COALESCE(d.package_version, ''), d.downloaded_at, d.client_ip::text
            FROM download_logs d
            INNER JOIN users u ON u.id = d.user_id
            LEFT JOIN tokens t ON t.id = d.token_id
            WHERE u.username = @owner_name
            ORDER BY d.id DESC
            LIMIT @limit
            ''',
            substitutionValues: {'owner_name': ownerName, 'limit': safeLimit},
          );

    return rows
        .map(
          (row) => DownloadRecord(
            id: (row[0] as num).toInt(),
            tokenId: (row[1] as num?)?.toInt() ?? 0,
            userId: (row[2] as num?)?.toInt(),
            tokenPrefix: row[3] == null ? 'unknown' : '${row[3]}_***',
            packageName: row[4] as String,
            version: row[5] as String,
            timestamp: _toRequiredIsoString(row[6]),
            ipAddress: row[7] as String?,
          ),
        )
        .toList();
  }

  DateTime _parseDbDate(dynamic value) {
    if (value is DateTime) return value.toUtc();
    return DateTime.parse(value.toString()).toUtc();
  }

  DateTime? _parseNullableDbDate(dynamic value) {
    if (value == null) return null;
    return _parseDbDate(value);
  }

  @override
  Future<bool> hasActiveEntitlement({
    required int userId,
    required String packageName,
  }) async {
    await _ready;
    final rows = await _db.query(
      '''
      SELECT 1 FROM customer_subscriptions
      WHERE user_id = @userId
        AND (package_name = @packageName OR package_name = '*')
        AND status = 'active'
        AND (expires_at IS NULL OR expires_at > NOW())
      LIMIT 1
      ''',
      substitutionValues: {'userId': userId, 'packageName': packageName},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<Map<String, String>> accessStatusFor(
    int userId,
    List<String> packageNames,
  ) async {
    if (packageNames.isEmpty) return const {};
    await _ready;
    final rows = await _db.query(
      '''
      SELECT
        p.name,
        EXISTS (
          SELECT 1 FROM customer_subscriptions cs
          WHERE cs.user_id = @userId
            AND (cs.package_name = p.name OR cs.package_name = '*')
            AND cs.status = 'active'
            AND (cs.expires_at IS NULL OR cs.expires_at > NOW())
        ) AS is_active,
        EXISTS (
          SELECT 1 FROM access_requests ar
          WHERE ar.user_id = @userId
            AND ar.package_name = p.name
            AND ar.status = 'pending'
        ) AS is_requested
      FROM UNNEST(@packageNames::text[]) AS p(name)
      ''',
      substitutionValues: {'userId': userId, 'packageNames': packageNames},
    );
    final result = <String, String>{};
    for (final row in rows) {
      final name = row[0] as String;
      final isActive = row[1] as bool;
      final isRequested = row[2] as bool;
      result[name] = isActive ? 'active' : (isRequested ? 'requested' : 'none');
    }
    return result;
  }

  @override
  Future<bool> hasAnyActiveSubscription(int userId) async {
    await _ready;
    final rows = await _db.query(
      '''
      SELECT 1 FROM customer_subscriptions
      WHERE user_id = @userId
        AND status = 'active'
        AND (expires_at IS NULL OR expires_at > NOW())
      LIMIT 1
      ''',
      substitutionValues: {'userId': userId},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<CustomerSubscription> setSubscription({
    required int userId,
    required String packageName,
    String tier = 'enterprise',
    String status = 'active',
    DateTime? expiresAt,
  }) async {
    await _ready;
    return _upsertSubscription(
      _db,
      userId: userId,
      packageName: packageName,
      tier: tier,
      status: status,
      expiresAt: expiresAt,
    );
  }

  Future<CustomerSubscription> _upsertSubscription(
    Session executor, {
    required int userId,
    required String packageName,
    required String tier,
    required String status,
    DateTime? expiresAt,
  }) async {
    final rows = await executor.query(
      '''
      INSERT INTO customer_subscriptions (user_id, package_name, tier, status, expires_at, updated_at)
      VALUES (@userId, @packageName, @tier, @status, @expiresAt, NOW())
      ON CONFLICT (user_id, package_name)
      DO UPDATE SET
        tier = EXCLUDED.tier,
        status = EXCLUDED.status,
        expires_at = EXCLUDED.expires_at,
        updated_at = NOW()
      RETURNING id, user_id, package_name, tier, status, starts_at, expires_at, created_at, updated_at
      ''',
      substitutionValues: {
        'userId': userId,
        'packageName': packageName,
        'tier': tier,
        'status': status,
        'expiresAt': expiresAt?.toUtc(),
      },
    );
    final row = rows.first;
    return CustomerSubscription(
      id: (row[0] as num).toInt(),
      userId: (row[1] as num).toInt(),
      packageName: row[2] as String,
      tier: row[3] as String,
      status: row[4] as String,
      startsAt: _parseDbDate(row[5]),
      expiresAt: _parseNullableDbDate(row[6]),
      createdAt: _parseDbDate(row[7]),
      updatedAt: _parseDbDate(row[8]),
    );
  }

  @override
  Future<List<CustomerSubscription>> listSubscriptions({
    int? userId,
    String? packageName,
  }) async {
    await _ready;
    final where = <String>[];
    final values = <String, dynamic>{};
    if (userId != null) {
      where.add('user_id = @userId');
      values['userId'] = userId;
    }
    if (packageName != null && packageName.isNotEmpty) {
      where.add('package_name = @packageName');
      values['packageName'] = packageName;
    }
    final whereClause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';

    final rows = await _db.query('''
      SELECT id, user_id, package_name, tier, status, starts_at, expires_at, created_at, updated_at
      FROM customer_subscriptions
      $whereClause
      ORDER BY id DESC
      ''', substitutionValues: values);
    return rows
        .map(
          (row) => CustomerSubscription(
            id: (row[0] as num).toInt(),
            userId: (row[1] as num).toInt(),
            packageName: row[2] as String,
            tier: row[3] as String,
            status: row[4] as String,
            startsAt: _parseDbDate(row[5]),
            expiresAt: _parseNullableDbDate(row[6]),
            createdAt: _parseDbDate(row[7]),
            updatedAt: _parseDbDate(row[8]),
          ),
        )
        .toList();
  }

  @override
  Future<bool> revokeSubscription({
    required int userId,
    required String packageName,
  }) async {
    await _ready;
    final rows = await _db.query(
      '''
      UPDATE customer_subscriptions
      SET status = 'cancelled', updated_at = NOW()
      WHERE user_id = @userId AND package_name = @packageName
      RETURNING id
      ''',
      substitutionValues: {'userId': userId, 'packageName': packageName},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<AccessRequestRecord> createAccessRequest({
    required int userId,
    required String packageName,
    String? notes,
  }) async {
    await _ready;
    final rows = await _db.query(
      '''
      INSERT INTO access_requests (user_id, package_name, notes, status, created_at, updated_at)
      VALUES (@userId, @packageName, @notes, 'pending', NOW(), NOW())
      ON CONFLICT (user_id, package_name) WHERE status = 'pending'
      DO UPDATE SET updated_at = access_requests.updated_at
      RETURNING id, user_id, package_name, status, notes, created_at, updated_at
      ''',
      substitutionValues: {
        'userId': userId,
        'packageName': packageName,
        'notes': notes,
      },
    );
    final row = rows.first;
    final user = await _db.query(
      'SELECT email FROM users WHERE id = @id LIMIT 1',
      substitutionValues: {'id': userId},
    );
    final email = user.isNotEmpty ? user.first[0] as String : 'unknown';

    return AccessRequestRecord(
      id: (row[0] as num).toInt(),
      userId: (row[1] as num).toInt(),
      userEmail: email,
      packageName: row[2] as String,
      status: row[3] as String,
      notes: row[4] as String?,
      createdAt: _parseDbDate(row[5]),
      updatedAt: _parseDbDate(row[6]),
    );
  }

  @override
  Future<List<AccessRequestRecord>> listAccessRequests({String? status}) async {
    await _ready;
    final hasStatus = status != null && status.isNotEmpty;
    final whereClause = hasStatus ? 'WHERE ar.status = @status' : '';
    final rows = await _db.query('''
      SELECT ar.id, ar.user_id, u.email, ar.package_name, ar.status, ar.notes, ar.created_at, ar.updated_at
      FROM access_requests ar
      JOIN users u ON u.id = ar.user_id
      $whereClause
      ORDER BY ar.created_at DESC
      ''', substitutionValues: hasStatus ? {'status': status} : const {});
    return rows
        .map(
          (row) => AccessRequestRecord(
            id: (row[0] as num).toInt(),
            userId: (row[1] as num).toInt(),
            userEmail: row[2] as String,
            packageName: row[3] as String,
            status: row[4] as String,
            notes: row[5] as String?,
            createdAt: _parseDbDate(row[6]),
            updatedAt: _parseDbDate(row[7]),
          ),
        )
        .toList();
  }

  @override
  Future<AccessRequestRecord?> resolveAccessRequest({
    required int id,
    required String status,
    String? tier,
    DateTime? expiresAt,
  }) async {
    await _ready;
    return _db.runTx((ctx) async {
      final rows = await ctx.query(
        '''
        UPDATE access_requests
        SET status = @status, updated_at = NOW()
        WHERE id = @id AND status = 'pending'
        RETURNING id, user_id, package_name, status, notes, created_at, updated_at
        ''',
        substitutionValues: {'id': id, 'status': status},
      );
      if (rows.isEmpty) return null;
      final row = rows.first;
      final userId = (row[1] as num).toInt();
      final packageName = row[2] as String;

      if (status == 'approved') {
        await _upsertSubscription(
          ctx,
          userId: userId,
          packageName: packageName,
          tier: tier ?? 'enterprise',
          status: 'active',
          expiresAt: expiresAt,
        );
      }

      final user = await ctx.query(
        'SELECT email FROM users WHERE id = @id LIMIT 1',
        substitutionValues: {'id': userId},
      );
      final email = user.isNotEmpty ? user.first[0] as String : 'unknown';

      return AccessRequestRecord(
        id: (row[0] as num).toInt(),
        userId: userId,
        userEmail: email,
        packageName: packageName,
        status: row[3] as String,
        notes: row[4] as String?,
        createdAt: _parseDbDate(row[5]),
        updatedAt: _parseDbDate(row[6]),
      );
    });
  }

  @override
  Future<Map<String, dynamic>> getAdminStats() async {
    await _ready;
    final pendingRows = await _db.query(
      "SELECT COUNT(*) FROM access_requests WHERE status = 'pending'",
      substitutionValues: const {},
    );
    final pendingCount = pendingRows.isNotEmpty
        ? (pendingRows.first[0] as num).toInt()
        : 0;

    final subRows = await _db.query(
      "SELECT COUNT(*) FROM customer_subscriptions WHERE status = 'active' AND (expires_at IS NULL OR expires_at > NOW())",
      substitutionValues: const {},
    );
    final activeCount = subRows.isNotEmpty
        ? (subRows.first[0] as num).toInt()
        : 0;

    final packageRows = await _db.query(
      'SELECT COUNT(*) FROM packages',
      substitutionValues: const {},
    );
    final totalPackages = packageRows.isNotEmpty
        ? (packageRows.first[0] as num).toInt()
        : 0;

    return {
      'pending_approvals': pendingCount,
      'active_subscriptions': activeCount,
      'total_packages': totalPackages,
    };
  }

  DateTime? _parseTimestamp(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return DateTime.parse(value).toUtc();
  }

  String? _toIsoString(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value.toUtc().toIso8601String();
    return value.toString();
  }

  String _toRequiredIsoString(dynamic value) {
    final iso = _toIsoString(value);
    if (iso == null) {
      throw StateError('Expected non-null timestamp from database');
    }
    return iso;
  }

  String _generateToken([int bytes = 32]) {
    final random = Random.secure();
    const hexChars = '0123456789abcdef';
    final prefix = List.generate(
      8,
      (_) => hexChars[random.nextInt(hexChars.length)],
    ).join();
    final data = List<int>.generate(bytes, (_) => random.nextInt(256));
    final randomPart = base64Url.encode(data).replaceAll('=', '');
    return '${prefix}_$randomPart';
  }

  String? _extractPrefix(String token) {
    final normalized = token.trim();
    if (normalized.length < 8) return null;

    final sepIndex = normalized.indexOf('_');
    if (sepIndex == -1) {
      return normalized.substring(0, 8);
    }
    if (sepIndex < 8) return null;

    return normalized.substring(0, sepIndex);
  }

  String _sha256Hex(String value) {
    final digest = sha256.convert(utf8.encode(value));
    return digest.toString();
  }

  String _hashPasswordBcrypt(String password) {
    return BCrypt.hashpw(password, BCrypt.gensalt());
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  String _generateSessionId([int bytes = 32]) {
    final random = Random.secure();
    final data = List<int>.generate(bytes, (_) => random.nextInt(256));
    return data.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static const Set<String> _validRoles = {
    'admin',
    'developer',
    'customer',
    'client',
  };
}
