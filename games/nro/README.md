# CloudCode Shared JVM beta
Một khách mỗi container. Upload game.jar Java ME rồi Start. Gõ auto 4 để mở 4 cửa sổ hoặc auto để dùng SLOT_COUNT (admin đặt 1–8, mặc định 4). AUTO_BOOT=1 tự mở đủ slot khi Start. Đăng nhập thủ công. stats đo RSS JVM và cgroup nếu có. halt tắt cả nhóm, chờ JVM thoát rồi mới auto lại. stop tắt server. Không có restart riêng từng acc. Đóng một cửa sổ có thể thoát toàn JVM.

Heap chung 160 MiB mặc định. Thử từ 2 acc và theo dõi docker stats, tăng dần. Không cam kết tiết kiệm RAM. Mỗi slot dùng ClassLoader riêng và Config.meHome ở slots/N/.microemulator. Vẫn chung user.home, thư mục làm việc, quyền và các thuộc tính toàn JVM. Chỉ dùng JAR tin cậy. Không trộn khách. Test trên volume mới, backup trước khi thử. Giữ v2 làm dự phòng. Dùng API nội bộ Java 8 cho AWT. Chưa xác minh giao diện, RMS thực, đăng nhập, Docker hoặc Wings. Build chạy test 8 đường dẫn config với MicroEmulator 2.0.4 từ Maven Central. Không có game đi kèm.

## Deployment

Build locally with docker build -t nro-test games/nro from the repository root.
The NRO workflow builds amd64 and arm64. Only master publishes to
ghcr.io/rumidaneko/yolks:nro-beta. Verify the package is readable by Wings,
then import egg-nro-shared.json and allocate a private TCP port. Keep the HTTP
endpoint behind an HTTPS proxy. Login as player with web-password.txt.

The desktop grid follows SLOT_COUNT at container start. Lower it to reduce framebuffer
memory. auto N changes the active client count only. The JVM starts with an 8 MiB
heap and targets 15–35% free heap after GC. Monitor CPU and pauses alongside stats.
PSS apportions shared pages. Compare cgroup usage with identical client workloads.

## D.  Reverse proxy TLS bắt buộc trước khi bán

Bên trong container: Xvfb không mở TCP. VNC và websockify chỉ nghe loopback;
nginx nghe trên SERVER_PORT và áp dụng HTTP Basic Auth cho noVNC và WebSocket.
Basic Auth không mã hoá nếu dùng HTTP; không đưa link HTTP trực tiếp cho khách.
Tạo subdomain HTTPS cho mỗi server và chặn truy cập trực tiếp allocation
từ Internet ở lớp firewall phù hợp với Docker. Chỉ cho reverse proxy và admin
tin cậy truy cập; nếu proxy ở node khác dùng mạng riêng hoặc WireGuard.
Không dùng chung một endpoint với nhiều tenant và không mở port VNC/websockify.
Không chỉ dựa vào UFW INPUT vì Docker published port có thể bypass INPUT.

Ví dụ nginx trên reverse proxy (thay domain, private IP:port và đường dẫn cert).
Đảm bảo chứng chỉ TLS đã được cấp và hostname DNS đã cấu hình.

```nginx
server {
    listen 443 ssl;
    server_name nro-123.example.com;
    ssl_certificate /etc/letsencrypt/live/nro-123.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/nro-123.example.com/privkey.pem;
    location / {
        proxy_pass http://10.0.0.10:30001;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header Authorization $http_authorization;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
        proxy_buffering off;
    }
}
```

URL: https://nro-123.example.com/vnc.html?autoconnect=1&resize=scale&path=websockify
Test Basic Auth và WebSocket trên browser thực trước khi mở bán. Nếu browser
không chuyển cached Basic Auth cho WebSocket, kiểm log proxy và triển khai
xác thực session/cookie ở ingress thay vì tắt auth. Giới hạn login ở ingress,
tách tenant, chặn truy cập mạng quản trị/nội bộ và giới hạn tài nguyên.
Client tải lên có thể chứa mã Java tùy ý; coi JAR như code không tin cậy.
