from __future__ import annotations

from app.db import session_scope
from app.models import Project


def test_project_code_index_searches_sources_and_excludes_sensitive_files(authed, workspace):
    source = workspace / "src" / "invoice.ts"
    source.parent.mkdir()
    source.write_text(
        "export function calculateInvoiceTotal(items: number[]): number {\n"
        "  return items.reduce((sum, item) => sum + item, 0);\n"
        "}\n",
        encoding="utf-8",
    )
    (workspace / ".env").write_text("API_KEY=not-a-real-secret-value", encoding="utf-8")
    (workspace / "credentials.json").write_text('{"token": "not-for-index"}', encoding="utf-8")

    with session_scope() as session:
        project = Project(name="Code index test", workspace_path=str(workspace))
        session.add(project)
        session.flush()
        project_id = project.id

    indexed = authed.post(f"/api/projects/{project_id}/index")
    assert indexed.status_code == 200, indexed.text
    assert indexed.json()["file_count"] == 1
    assert indexed.json()["chunk_count"] == 1

    search = authed.get(
        f"/api/projects/{project_id}/index/search",
        params={"q": "calculateInvoiceTotal"},
    )
    assert search.status_code == 200, search.text
    result = search.json()
    assert result["engine"] == "project-code-bm25"
    assert result["results"][0]["path"] == "src/invoice.ts"
    assert result["results"][0]["start_line"] == 1
    assert "not-a-real-secret-value" not in str(result)

    status = authed.get(f"/api/projects/{project_id}/index")
    assert status.status_code == 200
    assert status.json()["indexed"] is True

    cached = authed.post(f"/api/projects/{project_id}/index")
    assert cached.status_code == 200
    assert cached.json()["cached"] is True

    source.write_text("export function calculateTaxRate(rate: number): number { return rate; }\n",
                      encoding="utf-8")
    refreshed = authed.post(f"/api/projects/{project_id}/index")
    assert refreshed.status_code == 200
    assert refreshed.json()["cached"] is False
    refreshed_search = authed.get(
        f"/api/projects/{project_id}/index/search",
        params={"q": "calculateTaxRate"},
    )
    assert refreshed_search.json()["results"][0]["path"] == "src/invoice.ts"
