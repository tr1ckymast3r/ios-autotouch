// hermescore.c — HID dylib + HTTP server (injects into SpringBoard via DYLD_INSERT_LIBRARIES)
// Compile: clang -target arm64-apple-ios15.0 -isysroot <SDK> -dynamiclib -o hermescore.dylib hermescore.c -framework CoreFoundation

#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach_time.h>
#include <dlfcn.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>

#define HT_PORT 8887
#define HT_SENDER 0x8000000812345678ULL
#define MAX_REQ 8192

// ─── IOKit types ───
typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;

// ─── Function pointers ───
static IOHIDEventSystemClientRef (*_IOHIDEventSystemClientCreate)(CFAllocatorRef) = NULL;
static IOHIDEventRef (*_IOHIDEventCreateDigitizerEvent)(CFAllocatorRef, uint64_t, int, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, double, double, uint32_t) = NULL;
static void (*_IOHIDEventSetSenderID)(IOHIDEventRef, uint64_t) = NULL;
static void (*_IOHIDEventSetIntegerValue)(IOHIDEventRef, int, int) = NULL;
static void (*_IOHIDEventSystemClientDispatchEvent)(IOHIDEventSystemClientRef, IOHIDEventRef) = NULL;

static IOHIDEventSystemClientRef g_hid = NULL;
static int g_ready = 0;

// ─── Initialize IOKit symbols ───
static int htk_init(void) {
    if (g_hid) return 1;
    void *iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (!iokit) { fprintf(stderr, "[HT] dlopen IOKit failed\n"); return 0; }
    _IOHIDEventSystemClientCreate = dlsym(iokit, "IOHIDEventSystemClientCreate");
    _IOHIDEventCreateDigitizerEvent = dlsym(iokit, "IOHIDEventCreateDigitizerEvent");
    _IOHIDEventSetSenderID = dlsym(iokit, "IOHIDEventSetSenderID");
    _IOHIDEventSetIntegerValue = dlsym(iokit, "IOHIDEventSetIntegerValue");
    _IOHIDEventSystemClientDispatchEvent = dlsym(iokit, "IOHIDEventSystemClientDispatchEvent");
    if (!_IOHIDEventSystemClientCreate || !_IOHIDEventCreateDigitizerEvent || !_IOHIDEventSystemClientDispatchEvent) {
        fprintf(stderr, "[HT] Missing IOKit symbols\n"); return 0;
    }
    g_hid = _IOHIDEventSystemClientCreate(kCFAllocatorDefault);
    fprintf(stderr, "[HT] Init OK, HID=%p\n", (void*)g_hid);
    g_ready = 1;
    return g_hid ? 1 : 0;
}

// ─── Touch events ───
static void mk_ev(int x, int y, int mask, IOHIDEventRef *out) {
    uint64_t ts = mach_absolute_time();
    *out = _IOHIDEventCreateDigitizerEvent(kCFAllocatorDefault, ts, 0, 0, 1, mask, 0,0,0,0,0, x,y, 0,0,0, 1.0,1.0,0);
    if (*out) {
        _IOHIDEventSetSenderID(*out, HT_SENDER);
        _IOHIDEventSetIntegerValue(*out, 0x00700018, mask?1:0);
        _IOHIDEventSetIntegerValue(*out, 0x00700017, mask?1:0);
    }
}

static void do_tap(int x, int y) {
    if (!g_ready) htk_init();
    if (!g_hid) return;
    IOHIDEventRef ev;
    mk_ev(x,y,1,&ev); if(ev){_IOHIDEventSystemClientDispatchEvent(g_hid,ev);CFRelease(ev);}
    usleep(16000);
    mk_ev(x,y,0,&ev); if(ev){_IOHIDEventSystemClientDispatchEvent(g_hid,ev);CFRelease(ev);}
}

static void do_swipe(int x1,int y1,int x2,int y2,float dur) {
    if (!g_ready) htk_init();
    if (!g_hid) return;
    int n=(int)(dur*60.0); if(n<3)n=3;
    IOHIDEventRef ev;
    mk_ev(x1,y1,1,&ev); if(ev){_IOHIDEventSystemClientDispatchEvent(g_hid,ev);CFRelease(ev);}
    usleep(20000);
    for(int i=1;i<n;i++){float t=(float)i/n; int cx=x1+(int)((x2-x1)*t),cy=y1+(int)((y2-y1)*t);
        mk_ev(cx,cy,2,&ev); if(ev){_IOHIDEventSystemClientDispatchEvent(g_hid,ev);CFRelease(ev);}
        usleep((int)(dur*1000000.0/n));}
    mk_ev(x2,y2,0,&ev); if(ev){_IOHIDEventSystemClientDispatchEvent(g_hid,ev);CFRelease(ev);}
}

// ─── HTTP Server ───
static void send_json(int fd, const char *json) {
    char hdr[512];
    snprintf(hdr,sizeof(hdr),"HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nAccess-Control-Allow-Origin: *\r\nContent-Length: %zu\r\nConnection: close\r\n\r\n",strlen(json));
    write(fd,hdr,strlen(hdr));
    write(fd,json,strlen(json));
}

static void handle_req(int fd, char *buf) {
    char path[256]={0};
    sscanf(buf,"%*s %255s",path);
    char *body=strstr(buf,"\r\n\r\n");
    char *bstart=body?body+4:NULL;
    
    if(strcmp(path,"/health")==0) {
        char j[128]; snprintf(j,sizeof(j),"{\"status\":\"ok\",\"ready\":%d,\"hid\":\"%p\"}",g_ready,(void*)g_hid);
        send_json(fd,j);
    }else if(strcmp(path,"/touch")==0&&bstart){
        int x=200,y=300; sscanf(bstart,"{\"x\":%d,\"y\":%d",&x,&y);
        do_tap(x,y);
        char j[128]; snprintf(j,sizeof(j),"{\"status\":\"ok\",\"x\":%d,\"y\":%d}",x,y);
        send_json(fd,j);
    }else if(strcmp(path,"/swipe")==0&&bstart){
        int x1=100,y1=300,x2=300,y2=300; float dur=0.3f;
        sscanf(bstart,"{\"x1\":%d,\"y1\":%d,\"x2\":%d,\"y2\":%d,\"duration\":%f",&x1,&y1,&x2,&y2,&dur);
        do_swipe(x1,y1,x2,y2,dur);
        send_json(fd,"{\"status\":\"ok\"}");
    }else{
        send_json(fd,"{\"error\":\"unknown\"}");
    }
}

static void *http_thread(void *arg) {
    int s=socket(AF_INET,SOCK_STREAM,0);
    int opt=1; setsockopt(s,SOL_SOCKET,SO_REUSEADDR,&opt,sizeof(opt));
    struct sockaddr_in a={0}; a.sin_family=AF_INET; a.sin_addr.s_addr=INADDR_ANY; a.sin_port=htons(HT_PORT);
    if(bind(s,(struct sockaddr*)&a,sizeof(a))<0){fprintf(stderr,"[HT] bind failed\n");close(s);return NULL;}
    listen(s,5);
    fprintf(stderr,"[HT] HTTP on port %d (in SpringBoard)\n",HT_PORT);
    while(1){int c=accept(s,NULL,NULL); if(c<0)continue; char b[MAX_REQ]={0}; read(c,b,sizeof(b)-1); handle_req(c,b); close(c);}
    return NULL;
}

// ─── Constructor (runs when loaded into SpringBoard) ───
__attribute__((constructor))
static void ht_bootstrap(void) {
    fprintf(stderr,"[HT] Loaded into process\n");
    htk_init();
    pthread_t t;
    pthread_create(&t,NULL,http_thread,NULL);
    pthread_detach(t);
}
