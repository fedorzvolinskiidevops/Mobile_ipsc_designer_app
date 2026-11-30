import http.server
import os
import socketserver

os.chdir('/home/fedor/projects/mobile_ipsc_designer_app/build/web')


class NoCacheHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cache-Control', 'no-cache, no-store, must-revalidate')
        self.send_header('Pragma', 'no-cache')
        self.send_header('Expires', '0')
        super().end_headers()


class ThreadedServer(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


with ThreadedServer(('0.0.0.0', 8080), NoCacheHandler) as httpd:
    httpd.serve_forever()
