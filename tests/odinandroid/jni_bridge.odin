package main

import "core:c"
import "core:fmt"
import android "core:sys/android"

// JNI types (mirror core:sys/android/jni.odin)
jboolean :: u8
jbyte :: i8
jchar ::u16
jint ::i32
jlong :: i64
jsize :: jint
jobject :: rawptr
jclass :: jobject
jstring :: jobject
JNI_FALSE :: 0
JNI_VERSION_1_6 :: 0x00010006
JNI_OK :: 0
JNI_ERR :: -1
