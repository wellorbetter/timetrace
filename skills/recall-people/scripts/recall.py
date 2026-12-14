"""One authorized read per invocation. Accept a JSON object on stdin."""
import json
import os
import sqlite3
import sys
from pathlib import Path


def query(db, request):
    if not isinstance(request, dict):
        raise ValueError()
    operation = request.get("op")
    term = request.get("query", "")
    if not isinstance(term, str) or len(term) > 160:
        raise ValueError()
    term = term.strip()
    if operation == "context":
        return db.execute("SELECT profile,goals FROM settings WHERE enabled=1")
    if operation == "resolve_person" and term:
        return db.execute(
            "SELECT id,name,alias,relation FROM recall_people "
            "WHERE name=? OR alias=? ORDER BY id LIMIT 20", (term, term)
        )
    if operation in ("search_events", "open_commitments"):
        scope = request.get("scope", "personal")
        if scope not in ("personal", "work") or (not term and operation == "search_events"):
            raise ValueError()
        sql = ("SELECT id,person,name,summary,at,task,done,owner,due "
               "FROM recall_agenda WHERE work=? AND historical=0")
        params = [int(scope == "work")]
        if operation == "open_commitments":
            sql += " AND owner='self' AND task=1 AND done=0"
        if term:
            sql += " AND (instr(raw,?) OR instr(summary,?) OR instr(name,?))"
            params.extend((term, term, term))
        return db.execute(sql + " ORDER BY due IS NULL,due,at DESC,id DESC LIMIT 20", params)
    person = request.get("person")
    if type(person) is not int or person < 0:
        raise ValueError()
    if operation == "profile":
        return db.execute("SELECT * FROM recall_people WHERE id=?", (person,))
    scope = request.get("scope", "personal")
    if scope not in ("personal", "work"):
        raise ValueError()
    work = int(scope == "work")
    if operation == "get_evidence":
        event = request.get("event")
        if type(event) is not int:
            raise ValueError()
        return db.execute(
            "SELECT id,person,at,app,substr(raw,1,4000) AS raw,"
            "length(raw)>4000 AS truncated,historical FROM recall_scoped "
            "WHERE person=? AND id=? AND work=?", (person, event, work)
        )
    if operation not in ("find_events", "list_commitments"):
        raise ValueError()
    after, before = request.get("after", 0), request.get("before", 2**63 - 1)
    if type(after) is not int or type(before) is not int or after >= before:
        raise ValueError()
    sql = ("SELECT id,person,at,app,summary,task,done,historical,prior AS replaces "
           "FROM recall_scoped LEFT JOIN revisions ON updated=id "
           "WHERE person=? AND work=? AND at>=? AND at<?")
    params = [person, work, after, before]
    if operation == "list_commitments":
        sql += " AND task=1 AND done=0 AND historical=0"
    elif request.get("history") is not True:
        sql += " AND historical=0"
    if len(term) >= 3:
        sql += " AND id IN (SELECT rowid FROM words WHERE words MATCH ?)"
        params.append('"' + term.replace('"', '""') + '"')
    elif term:
        sql += " AND (instr(summary,?) OR instr(raw,?))"
        params.extend((term, term))
    return db.execute(sql + " ORDER BY at DESC,id DESC LIMIT 20", params)


def main():
    root = os.environ.get("LOCALAPPDATA")
    if not root:
        return {"error": "unavailable"}
    path = Path(root) / "TimeTrace" / "people.sqlite"
    try:
        request = json.load(sys.stdin)
        db = sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)
        db.row_factory = sqlite3.Row
        try:
            if not db.execute("SELECT 1 FROM settings WHERE enabled=1").fetchone():
                return {"error": "disabled"}
            return {"rows": [dict(row) for row in query(db, request)]}
        finally:
            db.close()
    except (ValueError, OverflowError):
        return {"error": "invalid_request"}
    except (OSError, sqlite3.Error):
        return {"error": "unavailable"}


if __name__ == "__main__":
    print(json.dumps(main(), ensure_ascii=True))
