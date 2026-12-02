---
topic: "Small language models for on-device AI"
audience: "informed non-specialist"
length: "1500-2500 words"
depth: standard
created: 2026-12-02
---
# Guideline — Small language models for on-device AI

## Angle
What small language models can realistically do when run locally on phones, laptops and edge devices today, how they are made small enough, and what trade-offs that brings compared with cloud-hosted large models.

## Must cover
- What counts as a "small language model" and the leading current model families (e.g. Phi, Gemma, Llama small variants, Qwen, Apple on-device models) with their sizes.
- Techniques that make models fit on devices: distillation, quantization, pruning, efficient architectures.
- Hardware and runtime stack: NPUs/mobile SoCs, memory limits, and inference frameworks (llama.cpp, MLC, ExecuTorch, Core ML, ONNX Runtime, etc.).
- Measured performance: benchmark quality versus larger models, tokens/sec, latency, memory and energy use on real devices.
- Use cases and trade-offs: privacy, offline use, cost, hybrid on-device/cloud designs, and current limitations.

## Out of scope
- Training large frontier models from scratch.
- Non-language models (pure vision or speech models) except where they are part of a multimodal SLM.
- Detailed vendor pricing of cloud APIs.

## Seed links
-
