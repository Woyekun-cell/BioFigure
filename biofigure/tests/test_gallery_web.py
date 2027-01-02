import io
import json
import os
from email.message import Message
from pathlib import Path
import runpy
import sys
import tempfile
import threading
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from PIL import Image

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"scripts"))
import gallery_web


class LocalGalleryWebTests(unittest.TestCase):
    def test_local_session_reads_without_network_and_manual_sync_does_not_enable_downloads(self):
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp)
            data = json.dumps({"figures": [{"id": "paper", "image": "assets/full.png", "thumbnail": "assets/thumb.png"}]})
            (cache / "gallery.json").write_text(data)
            (cache / "index.html").write_text('<script id="atlas-data" type="application/json">' + data + '</script>')
            (cache / ".revision").write_text("a" * 64)
            with patch("gallery_cache.urlopen", side_effect=AssertionError("unexpected network access")), \
                    patch("gallery_cache.OnlineGallery.refresh_if_due", return_value="checked") as refresh:
                site, online, local_store = gallery_web.open_gallery(cache)
                self.assertIsNone(online)
                handler = self.handler()
                server = handler.server
                server.online, server.local_store, server.site = online, local_store, site
                server.host_lock, server.ask_lock = threading.RLock(), threading.Lock()
                server.renderer = SimpleNamespace(lock=threading.Lock())
                server.profile = cache / "personal.sqlite"
                self.assertEqual(gallery_web.current_catalog(server)["gallery_revision"], "a" * 64)
                (cache / ".revision").write_text("b" * 64)
                state = gallery_web.sync_gallery(server, automatic=True)
                self.assertEqual(state["sync_status"], "local")
                self.assertEqual(state["revision"], "b" * 64)
                self.assertTrue(state["changed"])
                refresh.assert_not_called()
                handler.path = gallery_web.API + "skill-update"
                with patch("skill_update.gallery_status", return_value={}) as status:
                    handler.do_GET()
                    status.assert_called_once_with(server.profile, offline=True)
                gallery_web.sync_gallery(server)
                gallery_web.sync_gallery(server, automatic=True)
                server.offline = True
                with self.assertRaisesRegex(ValueError, "offline"):
                    gallery_web.sync_gallery(server)
                self.assertEqual(gallery_web.sync_gallery(server, automatic=True)["sync_status"], "local")
                refresh.assert_called_once_with(force=True, timeout=30)
                handler.path = "/BioFigure/assets/full.png"
                handler.do_GET()
                self.assertEqual(handler.responses[-1][0], 404)
                self.assertIsNone(server.online)
                self.assertFalse((site / "assets/full.png").exists())

    def test_empty_cache_requires_explicit_online_and_custom_site_never_syncs(self):
        with tempfile.TemporaryDirectory() as tmp, patch("gallery_cache.OnlineGallery") as cache_class:
            cache = Path(tmp).resolve()
            with self.assertRaisesRegex(ValueError, "--online"):
                gallery_web.open_gallery(cache)
            (cache / "gallery.json").write_text('{"figures":[]}')
            for settings in ({"site": cache}, {}):
                self.assertEqual(gallery_web.open_gallery(cache, **settings), (cache, None, None))
                with self.assertRaisesRegex(ValueError, "unavailable"):
                    gallery_web.sync_gallery(SimpleNamespace(online=None, local_store=None))
            cache_class.assert_not_called()
            cache_class.return_value.prepare.return_value = cache
            self.assertEqual(gallery_web.open_gallery(cache, online=True), (cache, cache_class.return_value, None))
            cache_class.return_value.prepare.assert_called_once_with()

    def test_reusing_gallery_only_checks_loopback_status(self):
        with patch.object(gallery_web, "HTTPConnection") as connection:
            response = connection.return_value.getresponse.return_value
            response.status = 200
            response.read.return_value = b'{"available":true,"hosts":[],"selected_host":"codex","stars":[]}'
            self.assertTrue(gallery_web.gallery_running(18807))
            connection.return_value.request.assert_called_once_with("GET", gallery_web.API + "status")

    def test_automatic_sync_returns_display_revision_and_leaves_active_work_alone(self):
        online = SimpleNamespace(revision="old", rows={"paper": {}}, refresh_if_due=None)
        server = SimpleNamespace(online=online, host_lock=threading.RLock(), ask_lock=threading.Lock(),
                                 renderer=SimpleNamespace(lock=threading.Lock()))
        def refresh(*, force, timeout):
            self.assertFalse(force)
            online.revision = "updated"
            return "checked"
        online.refresh_if_due = refresh
        with patch.object(gallery_web, "current_catalog") as reload_catalog:
            with server.ask_lock, self.assertRaises(gallery_web.HostBusy):
                gallery_web.sync_gallery(server, automatic=True)
            self.assertFalse(reload_catalog.called)
            result = gallery_web.sync_gallery(server, automatic=True)
            self.assertTrue(result["changed"])
            self.assertEqual(result["revision"], "updated")
            # Another open page can notice its obsolete revision even after one client synchronized.
            self.assertFalse(gallery_web.sync_gallery(server, automatic=True)["changed"])

    def test_gallery_cli_reuses_python_and_round_trips_unicode(self):
        with tempfile.TemporaryDirectory(prefix="BioFigure 中文 ") as tmp:
            site = Path(tmp)
            profile = site / "个人图库.sqlite"
            server = SimpleNamespace(site=site, profile=profile)
            self.assertEqual(gallery_web.gallery(server, "list"), [])
            self.assertFalse(profile.exists())
            image = site / "本机参考 图.png"
            Image.new("RGB", (20,20), "white").save(image)
            from gallery_personal import import_personal
            import_personal(profile, image.name, "image/png", image.read_bytes())
            self.assertEqual(gallery_web.gallery(server, "list")[0]["title"], "本机参考 图")

    def test_windows_entry_point_passes_spaced_paths_as_single_arguments(self):
        launch = runpy.run_path(str(gallery_web.CLI))["main"]
        site = r"C:\Users\测试用户\OneDrive - Lab\Desktop\BioFigure"
        with patch.object(os, "name", "nt"), patch.object(sys, "argv", ["biofigure", "gallery-web", "--site", site]), \
                patch.object(gallery_web.subprocess, "call", return_value=17) as call, self.assertRaises(SystemExit) as exit_code:
            launch()
        self.assertEqual(exit_code.exception.code, 17)
        command = call.call_args.args[0]
        self.assertEqual(command[0], sys.executable)
        self.assertEqual(command[-2:], ["--site", site])

    def handler(self,origin="http://127.0.0.1:18807"):
        handler=object.__new__(gallery_web.GalleryHandler)
        handler.path="/BioFigure/api/star"
        handler.headers=Message()
        payload=json.dumps({"id":"chosen","starred":True}).encode()
        for key,value in {"Host":"127.0.0.1:18807","Origin":origin,
                          "Content-Type":"application/json","Content-Length":str(len(payload))}.items():
            handler.headers[key]=value
        handler.rfile=io.BytesIO(payload)
        handler.server=SimpleNamespace(allowed_hosts={"127.0.0.1:18807"},
            rows={"chosen":{"image":"assets/chosen.webp"}})
        handler.responses=[]
        handler.send_json=lambda data,status=200:handler.responses.append((status,data))
        handler.send_error=lambda status:handler.responses.append((status,{}))
        return handler

    def test_stars_use_catalog_metadata_without_downloading_images(self):
        handler=self.handler()
        calls=[]
        handler.server.online=SimpleNamespace(ensure=lambda path:calls.append(("cache",path)))
        def cli(server,*args):
            calls.append(("cli",args[0]))
            return [{"id":"chosen","starred":True}] if args[0]=="list" else None
        with patch.object(gallery_web,"gallery",cli):
            handler.do_POST()
        self.assertEqual(calls,[("cli","star"),("cli","list")])
        self.assertEqual(handler.responses,[(200,{"stars":["chosen"]})])

    def test_render_requires_a_valid_target_before_fetching_and_keeps_all_references(self):
        handler = self.handler()
        handler.path = gallery_web.API + "render"
        server = handler.server
        server.host_lock = threading.RLock()
        server.rows = {key: {"id": key, "resources": {"data": [{"url": key+".csv"}]}}
                       for key in ("a","b","c")}
        with tempfile.TemporaryDirectory() as tmp:
            server.curation = Path(tmp) / "unused.sqlite"
            with patch.object(gallery_web, "RenderJobs") as jobs, patch("gallery_cache.OnlineGallery") as online:
                server.renderer = jobs.return_value
                server.online = online.return_value
                server.online.ensure_figures.return_value = {"b","c"}
                def send(target):
                    data = json.dumps({"ids":list(server.rows), "target_id":target, "instruction":"redraw"}).encode()
                    handler.headers.replace_header("Content-Length", str(len(data)))
                    handler.rfile = io.BytesIO(data)
                    handler.do_POST()
                send("invalid")
                server.online.ensure_figures.assert_not_called()
                server.renderer.start.assert_not_called()
                send("c")
                server.online.ensure_figures.assert_called_once_with(["a","b","c"], target="c")
                rows = server.renderer.start.call_args.args[1]
                self.assertEqual(list(rows), ["a","b","c"])
                self.assertEqual(rows["a"]["resources"], {})
                self.assertTrue(server.rows["a"]["resources"])
                self.assertTrue(rows["b"]["resources"] and rows["c"]["resources"])

    def test_foreign_origin_cannot_write_personal_profile(self):
        handler=self.handler("https://woyekun-cell.github.io")
        with patch.object(gallery_web,"gallery") as cli:
            handler.do_POST()
        self.assertEqual(handler.responses[0][0],403)
        cli.assert_not_called()

    def settings_server(self,path):
        return SimpleNamespace(host_file=path,host_lock=threading.RLock(),ask_lock=threading.Lock(),
                               renderer=SimpleNamespace(lock=threading.Lock(),host_name="codex",host_cli="codex",model=None),
                               host_name="codex",host_cli="codex",model=None)

    def test_host_model_settings_are_private_and_model_is_optional(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            a=self.settings_server(root/"a-host.json")
            b=self.settings_server(root/"b-host.json")
            with patch("agent_host.shutil.which",side_effect=lambda value:"/bin/"+value):
                saved=gallery_web.change_host(a,{"host":"opencode","model":""})
                self.assertEqual(saved["selected_host"],"opencode")
                self.assertIsNone(saved["model"])
                self.assertEqual(json.loads(a.host_file.read_text()),{"host":"opencode","model":None})
                self.assertFalse(b.host_file.exists())
                self.assertEqual(b.host_name,"codex")
                self.assertEqual(a.renderer.host_name,"opencode")

    def test_busy_host_change_keeps_previous_runtime_and_settings(self):
        with tempfile.TemporaryDirectory() as tmp:
            server=self.settings_server(Path(tmp)/"host.json")
            server.host_file.write_text('{"host":"codex","model":null}')
            previous=server.host_file.read_bytes()
            server.ask_lock.acquire()
            try:
                with self.assertRaises(gallery_web.HostBusy):
                    gallery_web.change_host(server,{"host":"claude","model":None})
            finally:
                server.ask_lock.release()
            self.assertEqual(server.host_name,"codex")
            self.assertEqual(server.host_file.read_bytes(),previous)
            with self.assertRaises(ValueError):
                gallery_web.change_host(server,{"host":"unlisted","model":None})

    def test_api_key_is_private_retained_only_for_same_endpoint_and_can_be_cleared(self):
        with tempfile.TemporaryDirectory() as tmp:
            server=self.settings_server(Path(tmp)/"host.json")
            body={"host":"api","model":"chosen-model","protocol":"openai",
                  "base_url":"https://models.example/v1/","api_key":"test-private-key"}
            with patch("agent_api.ApiAgent"):
                status=gallery_web.change_host(server,body)
                self.assertTrue(status["available"])
                self.assertTrue(status["api"]["key_set"])
                self.assertNotIn("test-private-key",json.dumps(status))
                if os.name != "nt":
                    self.assertEqual(os.stat(server.host_file).st_mode & 0o777,0o600)
                record=json.loads(server.host_file.read_text())
                self.assertEqual(record["api"]["api_key"],"test-private-key")
                self.assertEqual(record["api"]["base_url"],"https://models.example/v1")
                gallery_web.change_host(server,{**body,"api_key":""})
                self.assertEqual(server.api_settings["api_key"],"test-private-key")
                status=gallery_web.change_host(server,{**body,"api_key":"","base_url":"https://other.example/v1"})
                self.assertFalse(status["available"])
                self.assertFalse(status["api"]["key_set"])
                self.assertIsNone(server.renderer.agent)
                gallery_web.change_host(server,body)
                status=gallery_web.change_host(server,{**body,"clear_key":True})
                self.assertFalse(status["api"]["key_set"])

    def test_cli_switch_retains_saved_api_without_exposing_key(self):
        with tempfile.TemporaryDirectory() as tmp:
            server=self.settings_server(Path(tmp)/"host.json")
            body={"host":"api","model":"chosen-model","protocol":"anthropic",
                  "base_url":"https://api.anthropic.com/v1","api_key":"private"}
            with patch("agent_api.ApiAgent"),patch("agent_host.shutil.which",return_value="/bin/claude"):
                gallery_web.change_host(server,body)
                status=gallery_web.change_host(server,{"host":"claude","model":None})
                self.assertEqual(server.api_settings["api_key"],"private")
                self.assertIsNone(server.renderer.agent)
                self.assertNotIn('"api_key"',json.dumps(status))
                self.assertEqual(status["selected_host"],"claude")

    def test_invalid_or_unconstructable_api_does_not_overwrite_settings(self):
        with tempfile.TemporaryDirectory() as tmp:
            server=self.settings_server(Path(tmp)/"host.json")
            server.host_file.write_text('{"host":"codex","model":null}')
            before=server.host_file.read_bytes()
            body={"host":"api","model":"model","protocol":"openai","api_key":"secret"}
            for endpoint in ("http://remote.example/v1","https://user:password@example.com","https://api.example/v1?key=secret"):
                with self.assertRaises(ValueError):
                    gallery_web.change_host(server,{**body,"base_url":endpoint})
            with patch("agent_api.ApiAgent",side_effect=ValueError("Invalid endpoint")):
                with self.assertRaises(ValueError):
                    gallery_web.change_host(server,body)
            self.assertEqual(server.host_file.read_bytes(),before)
            self.assertEqual(server.host_name,"codex")

    def test_local_template_uses_current_catalog_and_escapes_html(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            web=root/"web"
            site=root/"site"
            web.mkdir()
            site.mkdir()
            (web/"index.html").write_text('<script id="atlas-data" type="application/json">__BIOFIGURE_CATALOG__</script>')
            data={"figures":[{"id":"private","title":"</script><script>bad()</script>"}]}
            (site/"gallery.json").write_text(json.dumps(data))
            handler=object.__new__(gallery_web.GalleryHandler)
            handler.server=SimpleNamespace(site=site)
            handler.wfile=io.BytesIO()
            handler.send_response=lambda status:None
            handler.send_header=lambda *args:None
            handler.end_headers=lambda:None
            with patch.object(gallery_web,"WEB",web):
                self.assertTrue(handler.send_local_ui("/BioFigure/"))
            html=handler.wfile.getvalue().decode()
            self.assertEqual(html.count("</script>"),1)
            self.assertNotIn("__BIOFIGURE_CATALOG__",html)
            self.assertEqual(json.loads(html.split(">",1)[1].rsplit("</script>",1)[0]),data)


if __name__=="__main__":
    unittest.main()
