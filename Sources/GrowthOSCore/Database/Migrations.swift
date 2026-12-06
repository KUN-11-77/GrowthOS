import Foundation

struct Migration {
    let version: Int
    let name: String
    let sql: String
}

enum Migrations {
    static let all: [Migration] = [
        Migration(version: 1, name: "001_core", sql: core),
        Migration(version: 2, name: "002_library", sql: library),
        Migration(version: 3, name: "003_health_growth", sql: healthGrowth),
        Migration(version: 4, name: "004_discovery", sql: discovery),
        Migration(version: 5, name: "005_fts", sql: fts),
        Migration(version: 6, name: "006_curation", sql: curation),
        Migration(version: 7, name: "007_capability_layers", sql: capabilityLayers),
        Migration(version: 8, name: "008_bilingual_titles", sql: bilingualTitles),
        Migration(version: 9, name: "009_sleep_score", sql: sleepScore),
        Migration(version: 10, name: "010_event_category_normalize", sql: eventCategoryNormalize),
        Migration(version: 11, name: "011_research_category", sql: researchCategory),
        Migration(version: 12, name: "012_capability_personalization", sql: capabilityPersonalization),
        Migration(version: 13, name: "013_course_category", sql: courseCategory),
    ]

    private static let core = #"""
    CREATE TABLE app_settings (
        key TEXT PRIMARY KEY NOT NULL,
        value TEXT NOT NULL,
        updated_at INTEGER NOT NULL
    );

    CREATE TABLE tasks (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        title TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'inbox' CHECK (status IN ('inbox','planned','doing','done','cancelled')),
        due_local_date TEXT,
        priority INTEGER NOT NULL DEFAULT 0,
        estimate_minutes INTEGER,
        goal_id TEXT,
        notes TEXT,
        completed_at INTEGER
    );
    CREATE INDEX idx_tasks_status_due ON tasks(status, due_local_date);
    CREATE INDEX idx_tasks_goal ON tasks(goal_id);

    CREATE TABLE focus_items (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        local_date TEXT NOT NULL,
        task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
        sort_order INTEGER NOT NULL DEFAULT 0,
        UNIQUE(local_date, task_id)
    );
    CREATE INDEX idx_focus_date ON focus_items(local_date, sort_order);

    CREATE TABLE events (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        title TEXT NOT NULL,
        start_at INTEGER NOT NULL,
        end_at INTEGER NOT NULL,
        zone TEXT NOT NULL,
        all_day INTEGER NOT NULL DEFAULT 0,
        start_local_date TEXT,
        end_local_date TEXT,
        location TEXT,
        notes TEXT,
        recurrence_rule TEXT,
        recurrence_until INTEGER,
        predecessor_id TEXT,
        reminder_minutes INTEGER,
        category TEXT
    );
    CREATE INDEX idx_events_range ON events(start_at, end_at);
    CREATE INDEX idx_events_predecessor ON events(predecessor_id);

    CREATE TABLE event_exceptions (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        event_id TEXT NOT NULL REFERENCES events(id) ON DELETE CASCADE,
        occurrence_start_at INTEGER NOT NULL,
        is_cancelled INTEGER NOT NULL DEFAULT 0,
        override_start_at INTEGER,
        override_end_at INTEGER,
        override_title TEXT,
        UNIQUE(event_id, occurrence_start_at)
    );
    CREATE INDEX idx_event_exceptions_event ON event_exceptions(event_id);

    CREATE TABLE time_blocks (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
        start_at INTEGER NOT NULL,
        end_at INTEGER NOT NULL
    );
    CREATE INDEX idx_time_blocks_start ON time_blocks(start_at);
    CREATE INDEX idx_time_blocks_task ON time_blocks(task_id);

    CREATE TABLE activities (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        kind TEXT NOT NULL,
        started_at INTEGER NOT NULL,
        ended_at INTEGER,
        task_id TEXT REFERENCES tasks(id) ON DELETE SET NULL,
        notes TEXT
    );
    CREATE INDEX idx_activities_started ON activities(started_at, ended_at);

    CREATE TABLE notes (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        kind TEXT NOT NULL,
        title TEXT,
        body_md TEXT NOT NULL DEFAULT '',
        privacy_level TEXT NOT NULL DEFAULT 'private' CHECK (privacy_level IN ('private','shareable')),
        status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published')),
        published_at INTEGER
    );
    CREATE INDEX idx_notes_kind ON notes(kind);
    CREATE INDEX idx_notes_updated ON notes(updated_at);

    CREATE TABLE note_versions (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        note_id TEXT NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
        version INTEGER NOT NULL,
        body_md TEXT NOT NULL,
        reason TEXT NOT NULL DEFAULT 'autosave',
        saved_at INTEGER NOT NULL,
        UNIQUE(note_id, version)
    );
    CREATE INDEX idx_note_versions_note ON note_versions(note_id, version);

    CREATE TABLE journal_entries (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        kind TEXT NOT NULL CHECK (kind IN ('dailyJournal','dailyReflection','weeklyReview','monthlyReview','quarterlyReview','annualReview','projectRetro')),
        local_date TEXT NOT NULL,
        note_id TEXT NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
        UNIQUE(kind, local_date)
    );
    CREATE INDEX idx_journal_kind_date ON journal_entries(kind, local_date);

    CREATE TABLE decisions (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        question TEXT NOT NULL,
        context TEXT,
        options_json TEXT NOT NULL DEFAULT '[]',
        chosen_option TEXT,
        expected_outcome TEXT,
        confidence TEXT,
        assumptions TEXT,
        disconfirming TEXT,
        review_local_date TEXT,
        outcome TEXT,
        reviewed_at INTEGER,
        note_id TEXT REFERENCES notes(id) ON DELETE SET NULL
    );
    CREATE INDEX idx_decisions_review ON decisions(review_local_date);

    CREATE TABLE principles (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        title TEXT NOT NULL,
        context TEXT,
        counterexamples TEXT,
        evidence TEXT,
        body_md TEXT,
        version_no INTEGER NOT NULL DEFAULT 1,
        supersedes_id TEXT
    );

    CREATE TABLE object_links (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        from_type TEXT NOT NULL,
        from_id TEXT NOT NULL,
        to_type TEXT NOT NULL,
        to_id TEXT NOT NULL,
        relation TEXT NOT NULL,
        UNIQUE(from_type, from_id, to_type, to_id, relation)
    );
    CREATE INDEX idx_object_links_to ON object_links(to_type, to_id);
    CREATE INDEX idx_object_links_from ON object_links(from_type, from_id);

    CREATE TABLE audit_log (
        id TEXT PRIMARY KEY NOT NULL,
        at INTEGER NOT NULL,
        action TEXT NOT NULL,
        object_type TEXT NOT NULL,
        object_id TEXT NOT NULL,
        detail TEXT
    );

    CREATE TABLE attachments (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        sha256 TEXT NOT NULL UNIQUE,
        relative_path TEXT NOT NULL,
        mime TEXT NOT NULL,
        byte_count INTEGER NOT NULL
    );

    CREATE TABLE external_references (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        source_system TEXT NOT NULL,
        external_id TEXT NOT NULL,
        title TEXT NOT NULL,
        url TEXT,
        snapshot_note TEXT,
        observed_at INTEGER NOT NULL
    );

    CREATE TABLE inbox_items (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        kind TEXT NOT NULL DEFAULT 'text' CHECK (kind IN ('text','url','book','task','event','note')),
        raw_text TEXT NOT NULL,
        url TEXT,
        title TEXT,
        status TEXT NOT NULL DEFAULT 'new' CHECK (status IN ('new','triaged','converted','archived')),
        payload_json TEXT NOT NULL DEFAULT '{}',
        converted_type TEXT,
        converted_id TEXT
    );
    CREATE INDEX idx_inbox_status ON inbox_items(status, created_at);

    CREATE TABLE conversion_log (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        inbox_item_id TEXT NOT NULL REFERENCES inbox_items(id) ON DELETE CASCADE,
        target_type TEXT NOT NULL,
        target_id TEXT NOT NULL,
        converted_at INTEGER NOT NULL,
        undone_at INTEGER
    );
    """#

    private static let library = #"""
    CREATE TABLE books (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        title TEXT NOT NULL,
        subtitle TEXT,
        isbn13 TEXT,
        language TEXT,
        publish_year INTEGER,
        publisher TEXT,
        cover_attachment_id TEXT REFERENCES attachments(id) ON DELETE SET NULL,
        status TEXT NOT NULL DEFAULT 'want' CHECK (status IN ('want','reading','paused','finished')),
        progress_unit TEXT NOT NULL DEFAULT 'page' CHECK (progress_unit IN ('page','percent','minute')),
        progress_value REAL NOT NULL DEFAULT 0,
        total_units REAL,
        reading_reason TEXT,
        source_note TEXT
    );
    CREATE UNIQUE INDEX idx_books_isbn_active ON books(isbn13) WHERE isbn13 IS NOT NULL AND deleted_at IS NULL;
    CREATE INDEX idx_books_status ON books(status);

    CREATE TABLE authors (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        name TEXT NOT NULL,
        normalized_name TEXT NOT NULL
    );
    CREATE UNIQUE INDEX idx_authors_normalized ON authors(normalized_name) WHERE deleted_at IS NULL;

    CREATE TABLE book_authors (
        book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        author_id TEXT NOT NULL REFERENCES authors(id) ON DELETE CASCADE,
        position INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (book_id, author_id)
    );

    CREATE TABLE collections (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        name TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'topic',
        sort_order INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE collection_items (
        collection_id TEXT NOT NULL REFERENCES collections(id) ON DELETE CASCADE,
        book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        position INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (collection_id, book_id)
    );

    CREATE TABLE reading_cycles (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        start_date TEXT NOT NULL,
        end_date TEXT,
        status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','finished','abandoned'))
    );
    CREATE INDEX idx_reading_cycles_book ON reading_cycles(book_id, start_date);

    CREATE TABLE reading_sessions (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        cycle_id TEXT REFERENCES reading_cycles(id) ON DELETE SET NULL,
        started_at INTEGER NOT NULL,
        ended_at INTEGER NOT NULL,
        start_progress REAL,
        end_progress REAL,
        key_points TEXT,
        questions TEXT,
        applications TEXT
    );
    CREATE INDEX idx_reading_sessions_book ON reading_sessions(book_id, started_at);
    CREATE INDEX idx_reading_sessions_started ON reading_sessions(started_at);

    CREATE TABLE people (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        name TEXT NOT NULL,
        aliases TEXT,
        expertise TEXT,
        website TEXT,
        blog TEXT,
        notes TEXT
    );

    CREATE TABLE sources (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        name TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'website',
        url TEXT,
        feed_url TEXT,
        owner_person_id TEXT REFERENCES people(id) ON DELETE SET NULL,
        description TEXT,
        last_checked_at INTEGER,
        etag TEXT,
        last_modified TEXT,
        failure_code TEXT,
        next_retry_at INTEGER,
        is_paused INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE source_items (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        source_id TEXT NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
        kind TEXT NOT NULL DEFAULT 'article',
        title TEXT NOT NULL,
        summary TEXT,
        canonical_url TEXT UNIQUE,
        published_at INTEGER,
        retrieved_at INTEGER NOT NULL,
        guid TEXT,
        duration_seconds INTEGER,
        transcript_url TEXT,
        rights_basis TEXT,
        extraction_state TEXT NOT NULL DEFAULT 'ok',
        listening_status TEXT NOT NULL DEFAULT 'unlistened',
        listening_progress REAL NOT NULL DEFAULT 0
    );
    CREATE INDEX idx_source_items_source ON source_items(source_id, published_at);

    CREATE TABLE claims (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        source_item_id TEXT NOT NULL REFERENCES source_items(id) ON DELETE CASCADE,
        claim_type TEXT NOT NULL DEFAULT 'book_recommendation',
        speaker_person_id TEXT REFERENCES people(id) ON DELETE SET NULL,
        publisher_person_id TEXT REFERENCES people(id) ON DELETE SET NULL,
        context_excerpt TEXT,
        location_hint TEXT,
        captured_at INTEGER NOT NULL,
        verification_state TEXT NOT NULL DEFAULT 'unverified' CHECK (verification_state IN ('unverified','verified','disputed')),
        is_primary INTEGER NOT NULL DEFAULT 1
    );
    CREATE INDEX idx_claims_source ON claims(source_item_id);

    CREATE TABLE recommendations (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        target_type TEXT NOT NULL DEFAULT 'book',
        target_title TEXT NOT NULL,
        target_isbn TEXT,
        canonical_url TEXT,
        score REAL,
        rationale TEXT,
        status TEXT NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','accepted','dismissed'))
    );

    CREATE TABLE recommendation_evidence (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        recommendation_id TEXT NOT NULL REFERENCES recommendations(id) ON DELETE CASCADE,
        claim_id TEXT NOT NULL REFERENCES claims(id) ON DELETE CASCADE,
        is_primary INTEGER NOT NULL DEFAULT 1,
        UNIQUE(recommendation_id, claim_id)
    );

    CREATE TABLE discovery_candidates (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        source_item_id TEXT REFERENCES source_items(id) ON DELETE SET NULL,
        target_type TEXT NOT NULL DEFAULT 'book',
        title TEXT NOT NULL,
        isbn TEXT,
        canonical_url TEXT,
        confidence REAL,
        reason TEXT,
        status TEXT NOT NULL DEFAULT 'new' CHECK (status IN ('new','reviewed','accepted','dismissed'))
    );
    """#

    private static let healthGrowth = #"""
    CREATE TABLE workout_templates (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        items_json TEXT NOT NULL DEFAULT '[]'
    );

    CREATE TABLE workouts (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        type TEXT NOT NULL,
        local_date TEXT NOT NULL,
        duration_minutes INTEGER,
        intensity INTEGER,
        notes TEXT,
        template_id TEXT REFERENCES workout_templates(id) ON DELETE SET NULL
    );
    CREATE INDEX idx_workouts_date ON workouts(local_date);

    CREATE TABLE exercise_sets (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        workout_id TEXT NOT NULL REFERENCES workouts(id) ON DELETE CASCADE,
        exercise_name TEXT NOT NULL,
        set_index INTEGER NOT NULL DEFAULT 0,
        weight_kg REAL,
        reps INTEGER,
        distance_km REAL,
        duration_seconds INTEGER,
        unit TEXT NOT NULL DEFAULT 'count'
    );
    CREATE INDEX idx_exercise_sets_workout ON exercise_sets(workout_id, set_index);

    CREATE TABLE sleep_records (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        sleep_at INTEGER NOT NULL,
        wake_at INTEGER NOT NULL,
        zone TEXT NOT NULL,
        quality INTEGER,
        energy INTEGER,
        kind TEXT NOT NULL DEFAULT 'night' CHECK (kind IN ('night','nap')),
        manual_duration_minutes INTEGER,
        correction_reason TEXT
    );
    CREATE INDEX idx_sleep_sleep_at ON sleep_records(sleep_at);

    CREATE TABLE capabilities (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        name TEXT NOT NULL,
        definition TEXT NOT NULL DEFAULT '',
        subskills TEXT,
        practice_methods TEXT,
        review_prompt TEXT,
        evidence_policy TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1
    );

    CREATE TABLE goals (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        title TEXT NOT NULL,
        direction TEXT,
        outcome TEXT,
        start_date TEXT,
        end_date TEXT,
        status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','achieved','paused','abandoned')),
        review_date TEXT,
        target_value REAL,
        current_value REAL,
        unit TEXT
    );
    CREATE INDEX idx_goals_status ON goals(status);

    CREATE TABLE evidence_links (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        capability_id TEXT NOT NULL REFERENCES capabilities(id) ON DELETE CASCADE,
        object_type TEXT NOT NULL,
        object_id TEXT NOT NULL,
        user_explanation TEXT NOT NULL DEFAULT '',
        confidence_text TEXT,
        observed_at INTEGER NOT NULL
    );
    CREATE INDEX idx_evidence_capability ON evidence_links(capability_id, observed_at);
    """#

    private static let discovery = #"""
    CREATE TABLE ai_suggestions (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1,
        kind TEXT NOT NULL,
        model TEXT,
        prompt_version TEXT NOT NULL,
        input_hash TEXT NOT NULL,
        content TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','accepted','rejected')),
        scope_json TEXT NOT NULL DEFAULT '{}'
    );

    CREATE TABLE consent_log (
        id TEXT PRIMARY KEY NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        purpose TEXT NOT NULL,
        scope_json TEXT NOT NULL DEFAULT '{}',
        provider TEXT NOT NULL,
        granted_at INTEGER NOT NULL,
        revoked_at INTEGER
    );
    """#

    private static let curation = #"""
    ALTER TABLE collections ADD COLUMN curator TEXT;
    ALTER TABLE collections ADD COLUMN source_note TEXT;
    ALTER TABLE collections ADD COLUMN description TEXT;
    ALTER TABLE collections ADD COLUMN verification_state TEXT NOT NULL DEFAULT 'unverified';
    ALTER TABLE collections ADD COLUMN is_curated INTEGER NOT NULL DEFAULT 0;
    """#

    private static let capabilityLayers = #"""
    ALTER TABLE capabilities ADD COLUMN layer TEXT NOT NULL DEFAULT 'core';
    UPDATE capabilities SET layer = 'support' WHERE name IN ('阅读学习', '身心基础');
    """#

    private static let bilingualTitles = #"""
    ALTER TABLE books ADD COLUMN title_zh TEXT;
    """#

    private static let sleepScore = #"""
    ALTER TABLE sleep_records ADD COLUMN sleep_score INTEGER;
    """#

    private static let eventCategoryNormalize = #"""
    UPDATE events SET category = NULL WHERE category = 'other';
    """#

    private static let researchCategory = #"""
    UPDATE events SET category = 'research'
    WHERE category IN ('study', 'other')
      AND (title LIKE '%科研%' OR title LIKE '%实验%' OR title LIKE '%论文%'
           OR title LIKE '%研究%' OR title LIKE '%文献%' OR title LIKE '%课题%'
           OR title LIKE '%组会%' OR lower(title) LIKE '%research%'
           OR lower(title) LIKE '%paper%' OR lower(title) LIKE '%lab%'
           OR lower(title) LIKE '%experiment%');
    """#

    private static let capabilityPersonalization = #"""
    UPDATE capabilities SET name = '系统工程与复杂问题分析' WHERE name = '复杂问题解决';
    UPDATE capabilities SET name = '技术深度与数理基础' WHERE name = '逻辑因果';
    UPDATE capabilities SET name = '独立研究与原创创造' WHERE name = '执行与目标';
    UPDATE capabilities SET name = '表达、沟通与国际协作' WHERE name = '表达沟通';
    UPDATE capabilities SET name = '商业与社会理解' WHERE name = '商业金融认知';
    UPDATE capabilities SET name = '身心健康与精力' WHERE name = '身心基础';
    UPDATE capabilities SET is_active = 0 WHERE name = '阅读学习';
    INSERT INTO capabilities(id, created_at, updated_at, name, definition, subskills, practice_methods, review_prompt, evidence_policy, sort_order, is_active, layer)
    SELECT 'cap-relationships-v1', 0, 0, '关系与生活质量',
           '保护家庭、亲密关系、友谊与生活体验，使长期成长不以牺牲生活为代价。',
           '家庭陪伴；关系维护；生活体验；边界与自由',
           '固定家庭时间；重要关系复盘；旅行与体验；拒绝不合理消耗',
           '过去一个月，你为重要关系留出了哪些不可被工作侵占的时间？',
           '这是约束项，不作为可打分的 KPI；用真实时间与经历记录。',
           6, 1, 'support'
    WHERE EXISTS (SELECT 1 FROM capabilities)
      AND NOT EXISTS (SELECT 1 FROM capabilities WHERE id = 'cap-relationships-v1');
    """#

    private static let courseCategory = #"""
    UPDATE events SET category = 'course' WHERE id LIKE 'course-%';
    """#

    private static let fts = #"""
    CREATE VIRTUAL TABLE books_fts USING fts5(
        book_id UNINDEXED, title, subtitle, isbn, authors,
        tokenize = 'unicode61 remove_diacritics 2'
    );

    CREATE VIRTUAL TABLE notes_fts USING fts5(
        note_id UNINDEXED, title, body,
        tokenize = 'unicode61 remove_diacritics 2'
    );

    CREATE VIRTUAL TABLE source_items_fts USING fts5(
        item_id UNINDEXED, title, summary, url,
        tokenize = 'unicode61 remove_diacritics 2'
    );

    CREATE TRIGGER books_fts_ai AFTER INSERT ON books BEGIN
        INSERT INTO books_fts(book_id, title, subtitle, isbn, authors)
        VALUES (new.id, new.title, coalesce(new.subtitle,''), coalesce(new.isbn13,''), '');
    END;

    CREATE TRIGGER books_fts_au AFTER UPDATE ON books BEGIN
        DELETE FROM books_fts WHERE book_id = old.id;
        INSERT INTO books_fts(book_id, title, subtitle, isbn, authors)
        VALUES (new.id, new.title, coalesce(new.subtitle,''), coalesce(new.isbn13,''), '');
    END;

    CREATE TRIGGER books_fts_ad AFTER DELETE ON books BEGIN
        DELETE FROM books_fts WHERE book_id = old.id;
    END;

    CREATE TRIGGER notes_fts_ai AFTER INSERT ON notes BEGIN
        INSERT INTO notes_fts(note_id, title, body)
        VALUES (new.id, coalesce(new.title,''), new.body_md);
    END;

    CREATE TRIGGER notes_fts_au AFTER UPDATE ON notes BEGIN
        DELETE FROM notes_fts WHERE note_id = old.id;
        INSERT INTO notes_fts(note_id, title, body)
        VALUES (new.id, coalesce(new.title,''), new.body_md);
    END;

    CREATE TRIGGER notes_fts_ad AFTER DELETE ON notes BEGIN
        DELETE FROM notes_fts WHERE note_id = old.id;
    END;

    CREATE TRIGGER source_items_fts_ai AFTER INSERT ON source_items BEGIN
        INSERT INTO source_items_fts(item_id, title, summary, url)
        VALUES (new.id, new.title, coalesce(new.summary,''), coalesce(new.canonical_url,''));
    END;

    CREATE TRIGGER source_items_fts_au AFTER UPDATE ON source_items BEGIN
        DELETE FROM source_items_fts WHERE item_id = old.id;
        INSERT INTO source_items_fts(item_id, title, summary, url)
        VALUES (new.id, new.title, coalesce(new.summary,''), coalesce(new.canonical_url,''));
    END;

    CREATE TRIGGER source_items_fts_ad AFTER DELETE ON source_items BEGIN
        DELETE FROM source_items_fts WHERE item_id = old.id;
    END;

    INSERT INTO books_fts(book_id, title, subtitle, isbn, authors)
        SELECT id, title, coalesce(subtitle,''), coalesce(isbn13,''), '' FROM books;
    INSERT INTO notes_fts(note_id, title, body)
        SELECT id, coalesce(title,''), body_md FROM notes;
    INSERT INTO source_items_fts(item_id, title, summary, url)
        SELECT id, title, coalesce(summary,''), coalesce(canonical_url,'') FROM source_items;
    """#
}

public enum Migrator {
    public static let latestVersion = Migrations.all.last?.version ?? 0

    public static func migrate(_ db: Database) throws {
        try db.execute("""
        CREATE TABLE IF NOT EXISTS schema_migrations (
            version INTEGER PRIMARY KEY NOT NULL,
            name TEXT NOT NULL,
            applied_at INTEGER NOT NULL
        );
        
""")
        let current = try db.scalarInt("SELECT COALESCE(MAX(version), 0) AS v FROM schema_migrations;")
        for migration in Migrations.all.sorted(by: { $0.version < $1.version }) {
            guard migration.version > current else { continue }
            try db.transaction {
                try db.execute(migration.sql)
                try db.run(
                    "INSERT INTO schema_migrations(version, name, applied_at) VALUES (?, ?, ?);",
                    [.int(Int64(migration.version)), .text(migration.name), .int(DateUtils.nowMillis())]
                )
                try db.execute("PRAGMA user_version = \(migration.version);")
            }
        }
        _ = try db.integrityCheck()
    }
}
