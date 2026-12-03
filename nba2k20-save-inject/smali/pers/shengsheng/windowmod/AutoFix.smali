.class public final Lpers/shengsheng/windowmod/AutoFix;
.super Ljava/lang/Object;
.source "AutoFix.java"


# direct methods
.method private constructor <init>()V
    .registers 1

    invoke-direct {p0}, Ljava/lang/Object;-><init>()V

    return-void
.end method

.method public static start()V
    .registers 3

    new-instance v0, Ljava/lang/Thread;

    new-instance v1, Lpers/shengsheng/windowmod/AutoFix$1;

    invoke-direct {v1}, Lpers/shengsheng/windowmod/AutoFix$1;-><init>()V

    const-string v2, "nba2k20-autofix"

    invoke-direct {v0, v1, v2}, Ljava/lang/Thread;-><init>(Ljava/lang/Runnable;Ljava/lang/String;)V

    const/4 v1, 0x1

    invoke-virtual {v0, v1}, Ljava/lang/Thread;->setDaemon(Z)V

    invoke-virtual {v0}, Ljava/lang/Thread;->start()V

    return-void
.end method
