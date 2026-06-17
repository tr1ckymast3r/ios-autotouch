// HTTPServer.m — Minimal HTTP server running inside SpringBoard
// Exposes REST API for touch injection
#import <UIKit/UIKit.h>
#import <sys/socket.h>
#import <netinet/in.h>
#import <arpa/inet.h>
#include "HIDInjector.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>

#define PORT 8887
#define MAX_REQ 8192

static void send_json(int fd, const char *json) {
    char resp[MAX_REQ];
    snprintf(resp, sizeof(resp),
        "HTTP/1.1 200 OK\r\n"
        "Content-Type: application/json\r\n"
        "Access-Control-Allow-Origin: *\r\n"
        "Content-Length: %zu\r\n"
        "Connection: close\r\n\r\n%s",
        strlen(json), json);
    write(fd, resp, strlen(resp));
}

static void handle_request(int fd, char *buf) {
    char method[8] = {0}, path[256] = {0};
    sscanf(buf, "%7s %255s", method, path);
    
    // Parse JSON body
    char *body = strstr(buf, "\r\n\r\n");
    char *body_start = body ? body + 4 : NULL;
    
    if (strcmp(path, "/health") == 0) {
        send_json(fd, "{\"status\":\"ok\",\"tweak\":\"HermesTouch\"}");
    }
    else if (strcmp(path, "/touch") == 0 && body_start) {
        int x = 200, y = 300;
        sscanf(body_start, "{\"x\":%d,\"y\":%d", &x, &y);
        ht_tap(x, y);
        char j[128];
        snprintf(j, sizeof(j), "{\"status\":\"ok\",\"x\":%d,\"y\":%d}", x, y);
        send_json(fd, j);
    }
    else if (strcmp(path, "/swipe") == 0 && body_start) {
        int x1=100, y1=300, x2=300, y2=300;
        float dur = 0.3f;
        sscanf(body_start, "{\"x1\":%d,\"y1\":%d,\"x2\":%d,\"y2\":%d,\"duration\":%f",
               &x1, &y1, &x2, &y2, &dur);
        ht_swipe(x1, y1, x2, y2, dur);
        send_json(fd, "{\"status\":\"ok\"}");
    }
    else {
        send_json(fd, "{\"status\":\"error\",\"msg\":\"unknown\"}");
    }
}

static void *http_thread(void *arg) {
    int sock = socket(AF_INET, SOCK_STREAM, 0);
    int opt = 1;
    setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt));
    
    struct sockaddr_in addr = {0};
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = INADDR_ANY;
    addr.sin_port = htons(PORT);
    
    if (bind(sock, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        NSLog(@"[HermesTouch] HTTP bind failed");
        close(sock);
        return NULL;
    }
    listen(sock, 5);
    NSLog(@"[HermesTouch] HTTP server on port %d", PORT);
    
    while (1) {
        int client = accept(sock, NULL, NULL);
        if (client < 0) continue;
        char buf[MAX_REQ] = {0};
        read(client, buf, sizeof(buf) - 1);
        handle_request(client, buf);
        close(client);
    }
    return NULL;
}

__attribute__((constructor))
static void start_http(void) {
    pthread_t t;
    pthread_create(&t, NULL, http_thread, NULL);
    pthread_detach(t);
}
