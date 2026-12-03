.class final Lpers/shengsheng/windowmod/AutoFix$1;
.super Ljava/lang/Object;
.source "AutoFix.java"

# interfaces
.implements Ljava/lang/Runnable;


# direct methods
.method constructor <init>()V
    .registers 1

    invoke-direct {p0}, Ljava/lang/Object;-><init>()V

    return-void
.end method


# virtual methods
.method public run()V
    .registers 14

    :loop
    :try_start_0
    invoke-static {}, Landroid/os/Process;->myPid()I

    move-result v0

    const-string v1, "libnba2k20_clean_opt.so"

    const-string v2, "r-xp"

    const/4 v3, 0x1

    invoke-static {v0, v1, v2, v3}, Lpers/shengsheng/windowmod/MemorySDK;->getBase(ILjava/lang/String;Ljava/lang/String;I)J

    move-result-wide v4

    const-wide/16 v6, 0x0

    cmp-long v0, v4, v6

    if-eqz v0, :try_end_0

    const-string v0, "/proc/self/mem"

    const-string v1, "rw"

    invoke-static {v0, v1}, Lpers/shengsheng/windowmod/MemorySDK;->open(Ljava/lang/String;Ljava/lang/String;)Lpers/shengsheng/windowmod/MemorySDK$IO;

    move-result-object v0

    const-wide/32 v1, 0x2e2b100

    add-long/2addr v1, v4

    invoke-virtual {v0, v1, v2}, Lpers/shengsheng/windowmod/MemorySDK$IO;->seek(J)V

    invoke-virtual {v0}, Lpers/shengsheng/windowmod/MemorySDK$IO;->readFloat()F

    move-result v1

    const/high16 v2, 0x430c0000

    cmpg-float v2, v1, v2

    if-ltz v2, :after_height

    const/high16 v2, 0x437a0000

    cmpl-float v2, v1, v2

    if-gtz v2, :after_height

    const-wide/32 v2, 0x2e2b100

    add-long/2addr v2, v4

    invoke-virtual {v0, v2, v3}, Lpers/shengsheng/windowmod/MemorySDK$IO;->seek(J)V

    const v1, 0x432a2e15

    invoke-virtual {v0, v1}, Lpers/shengsheng/windowmod/MemorySDK$IO;->writeFloat(F)V

    :after_height
    const-wide/32 v1, 0x2e6dca0

    add-long/2addr v1, v4

    invoke-virtual {v0, v1, v2}, Lpers/shengsheng/windowmod/MemorySDK$IO;->seek(J)V

    invoke-virtual {v0}, Lpers/shengsheng/windowmod/MemorySDK$IO;->readInt()I

    move-result v1

    if-ltz v1, :after_team

    const/16 v2, 0x1e

    if-gt v1, v2, :after_team

    const/16 v2, 0x1a

    if-eq v1, v2, :after_team

    const/16 v1, 0x1a

    const-wide/32 v2, 0x2e6dca0

    add-long/2addr v2, v4

    invoke-virtual {v0, v2, v3}, Lpers/shengsheng/windowmod/MemorySDK$IO;->seek(J)V

    invoke-virtual {v0, v1}, Lpers/shengsheng/windowmod/MemorySDK$IO;->writeInt(I)V

    :after_team
    invoke-virtual {v0}, Lpers/shengsheng/windowmod/MemorySDK$IO;->close()V

    :try_end_0
    .catch Ljava/lang/Throwable; {:try_start_0 .. :try_end_0} :catch_0

    :catch_0
    const-wide/16 v0, 0x1f4

    :try_start_1
    invoke-static {v0, v1}, Ljava/lang/Thread;->sleep(J)V
    :try_end_1
    .catch Ljava/lang/InterruptedException; {:try_start_1 .. :try_end_1} :catch_1

    :catch_1
    goto :loop
.end method
