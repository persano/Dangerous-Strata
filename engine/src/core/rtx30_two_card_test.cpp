// Copyright (c) 2026 Niko1221 and the Strata contributors
// SPDX-License-Identifier: MIT
//
// src/core/rtx30_two_card_test.cpp - the default of STRATA_RTX30_Q4_EXACT on two sm_86 cards, with a stubbed CUDA (no GPU needed).
//   rtx30_two_card_test <GiB of card 0> <GiB of card 1> <main card> <card asked first> <mode of card 0> <mode of card 1>
// The request and each card's answer are read once per process, so every case is its own run: a decision cached from the first card
// asked, and used for the other one, fails here even when the 20 GiB limit itself is right.
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

// the part of the CUDA runtime rtx30_q4.hpp uses
#define CUDART_VERSION 13000
enum cudaError_t { cudaSuccess = 0, cudaErrorInvalidDevice = 101 };
struct cudaDeviceProp {
    char name[256];
    size_t totalGlobalMem;
    int major, minor, integrated, multiProcessorCount;
};
static uint64_t card_bytes[2];
static int current_card = 0;
static int asked[2];
static cudaError_t cudaGetDeviceProperties(cudaDeviceProp* p, int dev) {
    if (dev < 0 || dev > 1) return cudaErrorInvalidDevice;
    *p = {};
    std::strcpy(p->name, "stub sm_86");
    p->totalGlobalMem = (size_t) card_bytes[dev];
    p->major = 8;
    p->minor = 6;
    p->multiProcessorCount = 82;
    ++asked[dev];
    return cudaSuccess;
}
static cudaError_t cudaGetDevice(int* dev) { *dev = current_card; return cudaSuccess; }
static cudaError_t cudaGetLastError() { return cudaSuccess; }

#include "strata/core/nv_defaults.hpp"
#include "strata/core/rtx30_q4.hpp"

static int fails = 0;
#define CHECK(c) do { if (!(c)) { std::printf("FAIL line %d: %s\n", __LINE__, #c); ++fails; } } while (0)

static void put(const char* name, const char* value) {
#ifdef _WIN32
    _putenv_s(name, value);
#else
    setenv(name, value, 1);
#endif
}

int main(int argc, char** argv) {
    if (argc != 7) { std::printf("usage: %s GiB0 GiB1 main first mode0 mode1\n", argv[0]); return 2; }
    for (int d = 0; d < 2; ++d) card_bytes[d] = (uint64_t) std::atoi(argv[1 + d]) << 30;
    const int main_card = std::atoi(argv[3]), first = std::atoi(argv[4]);
    const int want[2] = {std::atoi(argv[5]), std::atoi(argv[6])};

    // what apply_nv_defaults() writes for this main card, before anything reads the switch
    for (const auto& kv : strata::core::nv_default_env(8, 6, false, card_bytes[main_card]))
        if (kv.first == "STRATA_RTX30_Q4_EXACT") put(kv.first.c_str(), kv.second.c_str());

    for (int i = 0; i < 2; ++i) {
        const int d = i == 0 ? first : 1 - first;
        CHECK(strata::core::rtx30_q4_mode(d) == want[d]);
        current_card = d;
        CHECK(strata::core::rtx30_q4_mode() == want[d]);   // the overload that asks for the current card
    }
    // again in the other order: each card keeps its own answer
    for (int i = 0; i < 2; ++i) {
        const int d = i == 0 ? 1 - first : first;
        CHECK(strata::core::rtx30_q4_exact(d) == (want[d] == 1));
        current_card = d;
        CHECK(strata::core::rtx30_q4_mode() == want[d]);
    }
    CHECK(asked[0] <= 1 && asked[1] <= 1);
    std::printf("rtx30_two_card_test %s+%s main %d first %d: %s\n", argv[1], argv[2], main_card, first, fails ? "FAILED" : "ok");
    return fails ? 1 : 0;
}
