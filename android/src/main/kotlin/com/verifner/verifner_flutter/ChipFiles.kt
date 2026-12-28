package com.verifner.verifner_flutter

/** Why a reading stopped; [code] is the name of a Dart `ChipReadError`. */
class ChipReadException(val code: String, message: String, cause: Throwable? = null) : Exception(message, cause)

/** The files of a chip as read, untouched: the API authenticates them, not the phone. */
class ChipFiles(val sod: ByteArray, val dg1: ByteArray, val dg2: ByteArray?, val accessProtocol: String)
