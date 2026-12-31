// Stands in for the libraries of LÖVE that the Java part loads; the native engine needs none of them
__attribute__((visibility("default"))) void Java_org_love2d_android_GameActivity_nativeSetDefaultStreamValues(void *env, void *cls, int rate, int frames) { (void)env; (void)cls; (void)rate; (void)frames; }
