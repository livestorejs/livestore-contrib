//! Port of `packages/@livestore/livestore/src/SqliteDbWrapper.test.ts`.

mod common;

use common::todomvc::make_todo_mvc;
use livestore::sqlite::{ExecuteOptions, TableSet};
use serde_json::json;
use std::sync::{Arc, Condvar, Mutex};

#[tokio::test]
async fn invalidates_cached_reads_after_changeset_and_savepoint_rollback() {
    let store = make_todo_mvc().await;
    let db = store.sqlite_db_wrapper();
    db.execute("CREATE TABLE rollback_cache_test (id INTEGER PRIMARY KEY, value INTEGER)")
        .unwrap();
    db.execute("INSERT INTO rollback_cache_test VALUES (1, 1)")
        .unwrap();
    let read = || {
        db.select("SELECT value FROM rollback_cache_test", &[])
            .unwrap()[0]["value"]
            .clone()
    };
    let ((), changeset) = db
        .with_changeset(|| db.execute("UPDATE rollback_cache_test SET value = 2"))
        .unwrap();
    assert_eq!(read(), json!(2));
    let changeset = changeset.expect("changeset recorded");
    db.make_changeset(changeset)
        .invert()
        .unwrap()
        .apply()
        .unwrap();
    assert_eq!(read(), json!(1));
    db.execute("SAVEPOINT cache_test").unwrap();
    db.execute("UPDATE rollback_cache_test SET value = 3")
        .unwrap();
    assert_eq!(read(), json!(3));
    db.execute("ROLLBACK TO SAVEPOINT cache_test").unwrap();
    db.execute("RELEASE SAVEPOINT cache_test").unwrap();
    assert_eq!(read(), json!(1));
}

/// The no-op tracer is a `tracing` dispatcher that records nothing.
#[tokio::test]
async fn works_with_the_open_telemetry_api_no_op_tracer() {
    let _guard = tracing::subscriber::set_default(tracing::subscriber::NoSubscriber::default());
    let probe = tracing::info_span!("verify-noop-tracer");
    assert!(probe.is_disabled());
    drop(probe);

    // Store creation exercises the configureSQLite execute path.
    let store = make_todo_mvc().await;
    let db = store.sqlite_db_wrapper();
    let duration_ms = db
        .cached_execute(
            "CREATE TABLE noop_timing_test (id INTEGER)",
            &[],
            ExecuteOptions {
                has_no_effects: true,
                write_tables: None,
            },
        )
        .unwrap();
    assert_eq!(
        db.select("SELECT 1 AS value", &[]).unwrap(),
        vec![json!({ "value": 1 }).as_object().unwrap().clone()]
    );
    assert!(db.debug_info().query_frame_count > 0);
    assert!(db.debug_info().query_frame_duration >= 0.0);
    assert!(duration_ms >= 0.0);
}

fn todos() -> TableSet {
    ["todos".to_string()].into()
}

#[tokio::test]
async fn should_return_the_correct_tables_used() {
    let store = make_todo_mvc().await;
    assert_eq!(
        store.sqlite_db_wrapper().tables_used("select * from todos"),
        todos()
    );
}

#[tokio::test]
async fn should_handle_delete_from_statement_without_where_clause() {
    let store = make_todo_mvc().await;
    assert_eq!(
        store.sqlite_db_wrapper().tables_used("DELETE FROM todos"),
        todos()
    );
}

#[tokio::test]
async fn should_handle_insert_with_on_conflict_clause() {
    let store = make_todo_mvc().await;
    let sql = "INSERT INTO todos (id, text, completed) VALUES (?, ?, ?) ON CONFLICT(id) DO UPDATE SET text = ?";
    assert_eq!(store.sqlite_db_wrapper().tables_used(sql), todos());
}

/// Holds the thread whose default subscriber it is at the record of `sql-in-memory-select` that
/// says the select missed the cache: after the select read its rows and before the cache keeps
/// them, until the test lets it go.
struct HoldAfterSelect(Arc<(Mutex<(bool, bool)>, Condvar)>);

struct Missed(bool);

impl tracing::field::Visit for Missed {
    fn record_bool(&mut self, field: &tracing::field::Field, value: bool) {
        if field.name() == "sql.cached" && !value {
            self.0 = true;
        }
    }

    fn record_debug(&mut self, _: &tracing::field::Field, _: &dyn std::fmt::Debug) {}
}

impl tracing::Subscriber for HoldAfterSelect {
    fn register_callsite(
        &self,
        _: &'static tracing::Metadata<'static>,
    ) -> tracing::subscriber::Interest {
        tracing::subscriber::Interest::sometimes()
    }

    fn enabled(&self, metadata: &tracing::Metadata<'_>) -> bool {
        metadata.name() == "sql-in-memory-select"
    }

    fn new_span(&self, _: &tracing::span::Attributes<'_>) -> tracing::span::Id {
        tracing::span::Id::from_u64(1)
    }

    fn record(&self, _: &tracing::span::Id, values: &tracing::span::Record<'_>) {
        let mut missed = Missed(false);
        values.record(&mut missed);
        if !missed.0 {
            return;
        }
        let (state, changed) = &*self.0;
        let mut state = state.lock().unwrap();
        state.0 = true;
        changed.notify_all();
        while !state.1 {
            state = changed.wait(state).unwrap();
        }
    }

    fn record_follows_from(&self, _: &tracing::span::Id, _: &tracing::span::Id) {}

    fn event(&self, _: &tracing::Event<'_>) {}

    fn enter(&self, _: &tracing::span::Id) {}

    fn exit(&self, _: &tracing::span::Id) {}
}

/// A write on another thread that runs, and invalidates its tables, between a select and the keep
/// of the select's rows leaves no stale rows in the cache: the next read gives the write's row.
#[tokio::test]
async fn a_write_between_a_select_and_its_keep_leaves_no_stale_rows() {
    let store = make_todo_mvc().await;
    let db = store.sqlite_db_wrapper().clone();
    db.execute("CREATE TABLE stale_cache_test (id INTEGER PRIMARY KEY)")
        .unwrap();
    db.execute("INSERT INTO stale_cache_test VALUES (1)")
        .unwrap();
    let ids = |db: &livestore::sqlite::SqliteDbWrapper| {
        db.select("SELECT id FROM stale_cache_test ORDER BY id", &[])
            .unwrap()
            .into_iter()
            .map(|row| row["id"].clone())
            .collect::<Vec<_>>()
    };

    let hold = Arc::new((Mutex::new((false, false)), Condvar::new()));
    let (reader, holding) = (db.clone(), HoldAfterSelect(hold.clone()));
    let read =
        std::thread::spawn(move || tracing::subscriber::with_default(holding, || ids(&reader)));
    {
        let (state, changed) = &*hold;
        let mut state = state.lock().unwrap();
        while !state.0 {
            state = changed.wait(state).unwrap();
        }
    }
    db.execute("INSERT INTO stale_cache_test VALUES (2)")
        .unwrap();
    {
        let (state, changed) = &*hold;
        state.lock().unwrap().1 = true;
        changed.notify_all();
    }
    assert_eq!(
        read.join().unwrap(),
        vec![json!(1)],
        "the held read, selected before the write"
    );

    assert_eq!(
        ids(&db),
        vec![json!(1), json!(2)],
        "the read after the write"
    );
}
