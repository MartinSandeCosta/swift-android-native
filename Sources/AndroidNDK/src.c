//===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftAndroidNative open source project
//
// Copyright (c) 2024-2026 Skip.dev and SwiftAndroidNative project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftAndroidNative project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

#ifdef __ANDROID__
#include <dlfcn.h>
#include <jni.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/system_properties.h>
#include <unistd.h>

enum { UNKNOWN = -1, NOT_DEBUGGABLE = 0, DEBUGGABLE = 1, NO_APPLICATION = 2, NO_VM = 3 };

/// Read before any other library can change it.
static int dumpable_at_load;

__attribute__((constructor)) static void read_dumpable_at_load(void) {
    dumpable_at_load = prctl(PR_GET_DUMPABLE);
}

/// Apps run in `app_process`, which sets up the JNI invocation API. In any other process,
/// libnativehelper's `JNI_GetCreatedJavaVMs` aborts.
static int is_app_process(void) {
    char exe[256];
    ssize_t length = readlink("/proc/self/exe", exe, sizeof(exe) - 1);
    if (length < 0) {
        return 0;
    }
    exe[length] = 0;
    return strstr(exe, "/app_process") != NULL;
}

static JavaVM *find_vm(void) {
    if (!is_app_process()) {
        return NULL;
    }
    typedef jint (*GetCreatedJavaVMs)(JavaVM **, jsize, jsize *);
    // libnativehelper exports it from API 31, and libart before API 29. API 29 and 30 expose neither.
    const char *libraries[] = {NULL, "libnativehelper.so", "libart.so"};
    for (size_t i = 0; i < sizeof(libraries) / sizeof(*libraries); i++) {
        void *library = dlopen(libraries[i], RTLD_NOW | RTLD_NOLOAD);
        GetCreatedJavaVMs get = library ? (GetCreatedJavaVMs)dlsym(library, "JNI_GetCreatedJavaVMs") : NULL;
        JavaVM *vm = NULL;
        jsize count = 0;
        if (get && get(&vm, 1, &count) == JNI_OK && count > 0) {
            return vm;
        }
    }
    return NULL;
}

/// Reads `ActivityThread.currentApplication().getApplicationInfo().flags`.
static int application_flags_debuggable(JNIEnv *env) {
    // A message logged while the caller's exception is pending must not call into JNI.
    if ((*env)->ExceptionCheck(env)) {
        return UNKNOWN;
    }
    int result = NO_APPLICATION;
    if ((*env)->PushLocalFrame(env, 8) != JNI_OK) {
        (*env)->ExceptionClear(env);
        return UNKNOWN;
    }
    jclass activityThread = (*env)->FindClass(env, "android/app/ActivityThread");
    jmethodID currentApplication = activityThread == NULL ? NULL
        : (*env)->GetStaticMethodID(env, activityThread, "currentApplication", "()Landroid/app/Application;");
    jobject application = currentApplication == NULL ? NULL
        : (*env)->CallStaticObjectMethod(env, activityThread, currentApplication);
    if (application != NULL && !(*env)->ExceptionCheck(env)) {
        jclass context = (*env)->FindClass(env, "android/content/Context");
        jmethodID getApplicationInfo = context == NULL ? NULL
            : (*env)->GetMethodID(env, context, "getApplicationInfo", "()Landroid/content/pm/ApplicationInfo;");
        jobject info = getApplicationInfo == NULL ? NULL
            : (*env)->CallObjectMethod(env, application, getApplicationInfo);
        jclass infoClass = info == NULL || (*env)->ExceptionCheck(env) ? NULL : (*env)->GetObjectClass(env, info);
        jfieldID flags = infoClass == NULL ? NULL : (*env)->GetFieldID(env, infoClass, "flags", "I");
        if (flags != NULL) {
            const jint FLAG_DEBUGGABLE = 2;
            result = ((*env)->GetIntField(env, info, flags) & FLAG_DEBUGGABLE) ? DEBUGGABLE : NOT_DEBUGGABLE;
        }
    }
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        result = UNKNOWN;
    }
    (*env)->PopLocalFrame(env, NULL);
    return result;
}

static int read_application_debuggable(void) {
    JavaVM *vm = find_vm();
    if (vm == NULL) {
        return NO_VM;
    }
    JNIEnv *env = NULL;
    int attached = 0;
    jint status = (*vm)->GetEnv(vm, (void **)&env, JNI_VERSION_1_6);
    if (status == JNI_EDETACHED) {
        if ((*vm)->AttachCurrentThread(vm, &env, NULL) != JNI_OK) {
            return UNKNOWN;
        }
        attached = 1;
    } else if (status != JNI_OK) {
        return UNKNOWN;
    }
    int result = application_flags_debuggable(env);
    if (attached) {
        (*vm)->DetachCurrentThread(vm);
    }
    return result;
}

/// Without a reachable VM (API 29 and 30, or a process that is not an app), zygote's dumpable flag
/// stands in for the debuggable flag. Userdebug and eng devices make every app dumpable, so the
/// flag only counts on user builds.
static int dumpable_debuggable(void) {
    char debuggable[PROP_VALUE_MAX] = "";
    __system_property_get("ro.debuggable", debuggable);
    return dumpable_at_load == 1 && atoi(debuggable) != 1 ? DEBUGGABLE : NOT_DEBUGGABLE;
}

int swift_android_is_debuggable(void) {
    static _Atomic int cached = UNKNOWN;
    int result = atomic_load_explicit(&cached, memory_order_relaxed);
    if (result != UNKNOWN) {
        return result;
    }
    result = read_application_debuggable();
    if (result == NO_VM) {
        result = dumpable_debuggable();
    } else if (result != DEBUGGABLE && result != NOT_DEBUGGABLE) {
        // The application is not created yet. Redact and look again on the next message.
        return NOT_DEBUGGABLE;
    }
    atomic_store_explicit(&cached, result, memory_order_relaxed);
    return result;
}
#endif
