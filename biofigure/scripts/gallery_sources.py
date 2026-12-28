"""Resolve visible, separately addressable cards and their default search representatives."""
from contextlib import closing
import hashlib
import json
import sqlite3
from pathlib import Path

from personal_style import list_references


def curation_state(db):
    rows = db.execute("SELECT id, hidden, edits FROM cards")
    hidden, edits = [], {}
    for key, removed, record in rows:
        if removed:
            hidden.append(key)
        if record:
            edits[key] = json.loads(record)
    return {"hidden": hidden, "edits": edits}


def read_curation(path):
    if not path.is_file():
        return {"hidden": [], "edits": {}}
    with closing(sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)) as db:
        if db.execute("SELECT 1 FROM sqlite_master WHERE name='cards'").fetchone():
            return curation_state(db)
    return {"hidden": [], "edits": {}}


def material_listing(row):
    if row.get("_preferred_materials"):
        return row["_preferred_materials"]
    from gallery_handoff import is_script
    r=row.get("resources",{})
    if any(is_script(x.get("url","")) for x in r.get("code",[]) if isinstance(x,dict)):
        if any(x.get("url") and not x["url"].startswith(("https:", "http:")) for x in r.get("data",[]) if isinstance(x,dict)):
            return "paired"
        if row.get("data_in_code"):
            return "embedded"
        return "external_inputs" if r.get("data") else "incomplete"
    return "editable" if row.get("editable") else "preview_only"


def collect(public,profile,explicit,project,case_id,previews=None):
    from gallery_personal import personal_rows
    refs={r["id"]:r for r in list_references(profile)} if profile.is_file() else {}
    no={k for k,v in refs.items() if v.get('rejected')}
    edits,hidden,starred,personal={},set(),set(),[]
    if not explicit:
        state=read_curation(profile.with_name(profile.stem+"-gallery.sqlite"))
        edits,hidden=state['edits'],set(state['hidden'])
        starred={k for k,v in refs.items() if v.get('starred')}
        personal=personal_rows(profile)
        for r in personal:
            ref=refs[r['id']]
            r['keywords']=[*ref['tags'],ref.get('family') or '']
            if any('模拟' in t for t in ref['tags']):
                r['simulated']=True

    # Never accept a local path, a completion claim or an alias from an external index.
    merged={}
    for r in public+personal:
        item={**r,**edits.get(r['id'],{})}
        merged[r['id']]={k:v for k,v in item.items() if not k.startswith('_')}
    stats=dict(catalog_cards=len(public),personal_images=len(personal),
               hidden=len(hidden & set(merged)),visible_gallery=len(set(merged)-hidden))
    completed=[]
    if project:
        from gallery_completed import completed_rows
        completed=completed_rows()
    stats['project_completed']=len(completed)
    local={r["id"]:r for r in completed}
    linked={}
    published=set(merged)
    for r in completed:
        key=r['id']
        aliases=set(r['_aliases'])
        peers=aliases & published
        if (aliases | set(r.get('_panel_ids',()))) & hidden:
            hidden.add(key)
            continue
        if (aliases | set(r.get('_panel_ids',()))) & no:
            no.update(aliases)
        if aliases & starred:
            starred.update(aliases)
        if peers:
            target=key if key in peers else min(peers)
            linked[key]=target
            base=merged[target]
            base['_completion']=key
            base['_completed_row']=r
            if material_listing(base) not in ('paired','embedded') and material_listing(r) in ('paired','embedded'):
                base['_preferred_materials']=material_listing(r)
            base['keywords']=[*(base.get('keywords') or []),*r.get('keywords',[])]
            # An explicit completion ID remains accessible after the union is counted.
        else:
            merged[key]=r
    stats['linked_completed']=len(linked)
    stats['suppressed_completed']=len(set(local) & hidden)
    # Match primary-image bytes or a validated source PNG, never the title alone.
    private_links={}
    by_digest={'image-'+v['image'][1]:key for key,v in (previews or {}).items() if key in merged}
    for row in public:
        png=row.get('png')
        if isinstance(png,dict) and png.get("sha256") and row['id'] in (previews or {}):
            by_digest['image-'+png['sha256']]=row['id']
    for ref in personal:
        rid=ref['id']
        exact=by_digest.get(rid)
        if exact:
            from gallery_personal import safe_personal_image
            if 'image-'+hashlib.sha256(safe_personal_image(profile,rid).read_bytes()).hexdigest()!=rid:
                continue
        if exact and exact in merged and exact!=rid:
            if exact in hidden:
                hidden.add(rid)
                continue
            if rid in hidden:continue
            private_links[rid]=exact
            if rid in starred:starred.add(exact)
            if {rid,exact} & no:no.update((rid,exact))
            merged[exact]['keywords']=[*(merged[exact].get('keywords') or []),*ref['keywords']]
            merged[exact].setdefault('_personal_ids',[]).append(rid)
            merged[rid]['_original']=exact
            if merged[exact].get('_completion'):
                merged[rid]['_completion']=merged[exact]['_completion']
            continue
        for token in refs[rid]['tags']:
            if token not in local:
                continue
            src=local[token].get('_image')
            if not src or not Path(src).is_file():
                continue
            digest=hashlib.sha256(Path(src).read_bytes()).hexdigest()
            if rid!="image-"+digest:
                continue
            parent=linked.get(token,token)
            if parent in hidden or token in hidden:
                hidden.add(rid)
                continue
            if rid in hidden: continue
            private_links[rid]=parent
            if rid in starred:starred.add(parent)
            if {rid,parent,token} & no:no.update((rid,parent,token))
            merged[parent].setdefault('keywords',[]).extend(ref['keywords'])
            merged[rid]['_completion']=token
            merged[parent].setdefault('_personal_ids',[]).append(rid)
            break
    stats['linked_personal_images']=len(private_links)
    visible=[v for k,v in merged.items() if k not in hidden]
    stats['rejected']=sum(r['id'] in no and r['id'] not in private_links for r in visible)
    eligible=[r for r in visible if r['id'] not in no and r['id'] not in private_links]
    stats['searchable_designs']=len(eligible)
    stats['project_additions']=sum(bool(r.get('_completed')) for r in eligible)
    if case_id in linked:
        return [local[case_id]],starred,no,stats
    return (visible if case_id else eligible),starred,no,stats
