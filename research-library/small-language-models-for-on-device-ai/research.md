---
topic: "Small language models for on-device AI"
slug: small-language-models-for-on-device-ai
created: 2026-12-02
updated: 2026-12-02
runs: 1
---
# Small language models for on-device AI

## Executive summary
- There is no fixed parameter cutoff for an "SLM"; sources define it by deployability and give differing ranges (under 5B, 1-10B, up to 14B, up to 30B). Leading on-device families run from sub-1B to about 4B: Gemma 3n/4 (E2B/E4B), Phi-4-mini (3.8B), Qwen3 (0.6B-4B), Llama 3.2 (1B/3B), SmolLM3 (3B) and Apple's ~3B on-device model. [S9, S10, S11, S12, S13, S17, S1, S2, S3, S4, S5]
- Models fit on devices through quantization (4-bit weights roughly quarter the memory), pruning plus distillation, data curation and mobile-specific architectures; 4-bit costs little on larger models but can hurt 1B-class models badly. [S34, S35, S37, S27, S19, S31]
- The runtime stack is fragmented by vendor: Windows ML/ONNX Runtime on Copilot+ NPUs (40+ TOPS), Core AI/MLX/Core ML on Apple, LiteRT and AICore on Android, ExecuTorch, llama.cpp and MLC LLM across backends. [S50, S57, S59, S58, S39, S41]
- Real-device measurements show large spreads: a 1.5B 4-bit model ran at 131.7 tok/s on a laptop GPU but 6.9 tok/s on an NPU and about 9.9-22.6 tok/s on phones, with phones throttling under sustained load; decode speed is bound by memory bandwidth. [S66, S45]
- Trade-offs: privacy, offline use and zero token cost versus limited context (4K on Apple's on-device model), factual errors, and thermal/battery limits; vendors document hybrid routing to cloud models. [S67, S69, S15, S71]

## Findings

### What counts as an SLM and the leading model families
- No fixed parameter cutoff defines an SLM; sources mostly define it by on-device deployability. [S9]
  > ~ "The sources agree there is no fixed parameter cutoff for a small language model." — S9 (search-result summary)
- Range estimates differ: under 5B, 1-10B, about 0.5-14B, or "typically 30 billion or fewer" (TechTarget). [S10]
  > ~ "A TechTarget comparison puts SLMs at typically 30 billion or fewer" — S10 (paraphrase)
- Phi-4-mini-instruct: 3.8B-parameter dense decoder-only model, 128K context, MIT license, released February 2025, positioned for memory/compute constrained environments. [S11]
  > "Phi-4-mini-instruct has 3.8B parameters and is a dense decoder-only Transformer model." — S11
- Gemma 4 (released 2026-04-02) includes E2B and E4B edge models with about 2B and 4B effective parameters, a 128K context window, native audio input, built for phones and offline use, under Apache 2.0 (a change from earlier Gemma terms). [S12]
  > "these models activate an effective 2 billion and 4 billion parameter footprint during inference" — S12
  > "Gemma 4 is released under a commercially permissive Apache 2.0 license." — S12
- Gemma 3n uses effective sizes E2B and E4B (total 5B/8B per the developer guide), 32K total context, and accepts text, image, video and audio input with text output; open weights licensed for responsible commercial use under Gemma terms. [S13, S14]
  > "operate at an effective size of 2B and 4B parameters" — S13
- Qwen3 small models: 0.6B (0.44B non-embedding, 28 layers), 1.7B (28 layers) and 4B (3.6B non-embedding, 36 layers), all Apache 2.0 with 32,768-token native context. A secondary listing gives the family as 0.6B-14B plus a 30B-A3B model with 128K context. [S1, S2, S3, S18]
  > "Number of Parameters: 4.0B" / "Context Length: 32,768 natively" / "License: apache-2.0" — S3
- Llama 3.2 1B (1.23B) and 3B use the Llama 3.2 Community License, "a custom, commercial license agreement," not Apache or MIT; 128K context, released September 2024; a secondary source says the licence restricts apps with 700M+ monthly active users. [S4, S18]
  > "Use of Llama 3.2 is governed by the Llama 3.2 Community License (a custom, commercial license agreement)." — S4
- SmolLM3 is a 3B Apache 2.0 model trained on 64K context, extendable to 128K via YaRN, with 6 natively trained languages; its vendor-reported IFEval is 76.7 versus 65.6 for Qwen2.5-3B (vendor-reported, not independent). [S17]
  > "SmolLM3 is a 3B parameter language model designed to push the boundaries of small models." — S17
- Apple's on-device foundation model is a 3B-parameter model optimized for Apple silicon (KV-cache sharing; 2-bit quantization-aware training described in the report). [S5]
  > "a 3B-parameter on-device model optimized for Apple silicon through architectural innovations such as KV-cache sharing" — S5
- Apple's on-device model has a 4096-token context window per session (TN3193, revised 2026-03-31); its larger Private Cloud Compute model is reported at 32K shared context. [S15, S16, S70]
  > "Apple's on-device foundation model has a context window of 4096 tokens per language model session." — S15
- Independent index scores show newer small models pulling ahead: Artificial Analysis (March 2026) scored Qwen3 4B 2507 at 18 versus 27 for Qwen3.5 4B; Qwen3 1.7B about 13 vs 16 for Qwen3.5 2B; Qwen3 0.6B 6.5 vs 9 for Qwen3.5 0.8B. Its page ranks Qwen3 0.6B (non-reasoning) at the bottom of its size class (snippet). [S6, S7]
  > "the 4B gains 9 points over Qwen3 4B 2507 (18 to 27)" — S6
- Qwen's own tables, as reproduced by a blog, claim Qwen3.5 4B beats GPT-5-Nano and Gemini 2.5 Flash on several vision benchmarks (vendor-reported, snippet only). [S8]
- Google's Gemini Nano 4 is in AICore developer preview (May 2026), with a production path via the ML Kit GenAI Prompt API and flagship-device availability slated for later in 2026. [S60]

### Techniques that make models small
- Quantization: INT4 weight-only (W4A16) quantization is "more competitive than expected, rivaling 8-bit quantization" in a large accuracy-performance study. [S31]
  > "INT4 weight-only (W4A16-INT) is more competitive than expected, rivaling 8-bit quantization." — S31
- At 4-bit, small models suffer more: Llama-3.2-1B dropped 25.32% on GSM8k and 16.01% on IFEval under weight-only quantization, while 70B-scale models stayed stable; declines were larger for GPTQ than AWQ. [S19, S33]
  > "For smaller models, such as Llama-3.2-1B, 4-bit quantization causes particularly severe accuracy drops" — S19
- A January 2026 llama.cpp study on Llama-3.1-8B-Instruct (not a small model) found K-quant 4-bit variants essentially matching F16 on GSM8K (77.33 Q4_K_S, 77.41 Q4_K_M); Q4_0 dipped on TruthfulQA (52.68 vs 54.79 for F16) while Q4_1 and Q8_0 stayed close. [S21]
  > "the K-quantized variants essentially matching baseline at 77.33 (Q4_K_S) and 77.41 (Q4_K_M)." — S21
- A long-context study reports 4-bit AWQ and GPTQ losing on average 1-3% and BNB-nf4 losing 6.9% (snippet only, model size not stated). [S20]
- A community Qwen3-4B benchmark reports Q4_K_M perplexity 13.73 (no imatrix) and 13.68 (imatrix) versus 15.66 and 14.82 for Q3_K_M, suggesting Q3 costs more than Q4 (snippet only). [S22]
- Quantization-aware training: Google reports its Gemma 3 QAT cut the perplexity drop at Q4_0 by 54% (llama.cpp perplexity, ~5,000 fine-tuning steps; vendor self-report). [S34]
  > "We reduce the perplexity drop by 54% (using llama.cpp perplexity evaluation) when quantizing down to Q4_0." — S34
- Weight memory falls roughly 4x from BF16 to int4: Gemma 3 27B from 54 GB to 14.1 GB; Gemma 3 1B from 2 GB to 0.5 GB (weights only; KV cache adds more). [S34]
- Pruning plus distillation: Minitron reports up to 16% MMLU improvement over models trained from scratch, using up to 40x fewer training tokens. [S35]
  > "requires up to 40x fewer training tokens per model compared to training from scratch." — S35
- In the Minitron follow-up on Llama 3.1 8B, width-pruned variants beat depth-pruned at 4B while depth-pruned run faster; a hybrid Mamba-Transformer study also found width pruning beating depth pruning at 50% compression (8B to 4B). [S36, S38]
- Distillation efficiency: a January 2026 preprint says a distilled 8B model is over 2,000x more compute-efficient than training its vanilla counterpart, with reasoning on par with models ten times its size; Apertus reports distilling its family cost under 12% of original pretraining FLOPs (3.7E23 original vs 2.4E22 distilled); DistilBERT (2019 encoder) was 40% smaller and 60% faster. [S28, S29, S30]
  > "We find that creating a distilled 8B model is over 2,000 times more compute-efficient than training its vanilla counterpart," — S28
- Data curation: Phi-3-mini (3.8B), trained on heavily filtered web data plus synthetic data, reports 69% MMLU and 8.38 MT-bench (self-reported). [S37]
  > "phi-3-mini achieves 69% on MMLU and 8.38 on MT-bench." — S37
- Efficient architectures: MobileLLM uses deep-and-thin designs, embedding sharing and grouped-query attention, reporting +2.7%/+4.3% accuracy over prior 125M/350M state of the art; gains come from the combined design, not isolated components. [S27]
  > "attains a remarkable 2.7%/4.3% accuracy boost over preceding 125M/350M state-of-the-art models." — S27
- Gemma 3n Per-Layer Embeddings (PLE) can be kept out of main model memory: the E2B model loads over 5B parameters in standard execution but has an effective memory load of about 1.91B with parameter skipping and PLE caching. [S25]
  > "effective memory load of just under 2 billion (1.91B) parameters" — S25
- Gemma 3 interleaves 5 local sliding-window layers per global layer; an ablation (1:3 ratio, 2B model, 32k context) cut KV-cache memory overhead from 60% to under 15% without notably affecting perplexity (snippet only). [S26]

### Hardware and runtime stack
- Microsoft says many Windows AI features need an NPU running at 40+ TOPS; Copilot+ requirements also include 16GB DDR5/LPDDR5 memory and 256GB storage. Reported NPU ratings above the floor include Intel Core Ultra Series 3 (50 TOPS) and AMD Ryzen AI 400 (60 TOPS); first-generation Snapdragon X Hexagon is up to 45 TOPS. [S50, S54, S55, S53]
  > "Many of the new Windows AI features require an NPU with the ability to run at 40+ TOPS" — S50
- Windows ML (GA September 2025) is Microsoft's recommended NPU path; it uses ONNX Runtime and automatically selects execution providers such as QNN (Qualcomm) or OpenVINO (Intel), falling back to GPU or CPU. Qualcomm says ORT v1.23 improved LLM prompt processing, KV-cache and token generation on Hexagon; AMD documents Foundry Local and Windows ML with ONNX Runtime GenAI for its NPU. [S50, S51, S52, S56]
  > "Windows ML still uses ONNX Runtime as its inference engine, but abstracts away the complexity of EP management." — S50
- Apple: the Foundation Models framework is a native Swift API to on-device and Private Cloud Compute models; Core AI is the new framework for running models on device "with zero server dependencies and zero token costs"; Core ML is positioned for traditional ML; MLX is an open-source array framework supporting Metal 4 and GPU Neural Accelerators. [S57]
  > "If you're interested in bringing LLMs and other generative AI models into your app, check out Core AI." — S57
- ExecuTorch backends by hardware: Core ML (Apple NPU/GPU/CPU), MLX (Apple GPU), Qualcomm and MediaTek (Android NPU), Samsung Exynos, OpenVINO; Core AI is listed as experimental on OS 27. [S58]
- Google LiteRT (January 2026) has production-ready NPU integrations with MediaTek and Qualcomm, pre-compiles models per SoC and falls back to GPU/CPU; LiteRT-LM is the LLM orchestration layer powering Gemini Nano across Google products. [S59]
  > "Our first production-ready integrations with MediaTek and Qualcomm are available now." — S59
- llama.cpp aims at inference "with minimal setup and state-of-the-art performance on a wide range of hardware"; Metal is on by default on macOS; CUDA, Vulkan, SYCL, HIP, OpenCL (Adreno), MUSA, CANN and OpenVINO are buildable, OpenVINO being "the only backend with support for Intel NPU." [S61, S39]
  > "OpenVINO is the only backend with support for Intel NPU." — S39
- llama.cpp on Snapdragon supports CPU, Adreno GPU (OpenCL) and Hexagon NPU; a single NPU session provides about 3.5GB of virtual address space, and larger models are mapped and unmapped during graph execution. [S40]
  > "A single NPU session provides ~3.5GB of available virtual address space." — S40
- MLC LLM lists Vulkan (AMD/NVIDIA/Intel GPUs), Metal (macOS and iOS), OpenCL for Android Adreno and Mali, and WebGPU/WASM. [S41]
- Ollama previewed MLX-powered inference on Apple silicon on 2026-03-30, using M5 GPU Neural Accelerators for time to first token. A secondary snippet says Ollama still routes GGUF through llama.cpp and LM Studio wraps llama.cpp and MLX (unverified). [S42, S43]
- Memory is the binding constraint: first-token generation is compute-bound, subsequent tokens are bounded by memory bandwidth (M4 120GB/s, M5 153GB/s). A snippet-level estimate says only about 2-3GB of an 8GB phone is free for a model, and 12GB is cited as a Gemini Intelligence minimum (unmeasured). [S45, S49, S48]
  > "Generating subsequent tokens is bounded by memory bandwidth, rather than by compute ability." — S45
- Apple Neural Engine's role for LLMs is unsettled: a preprint runs batched prefill on the ANE via Core ML and decoding on the MLX GPU, matching MLX GPU speed for a 2B BF16 model on an M2 Ultra (snippet only). [S46]

### Measured performance on real devices
- Qwen 2.5 1.5B (4-bit) across platforms: RTX 4050 laptop GPU 131.7 tok/s at 34.1 W; Hailo-10H NPU 6.9 tok/s under 2 W; iPhone 16 Pro about 22.6 tok/s sustained; Galaxy S24 Ultra about 9.9 tok/s. [S66]
  > "the Hailo-10H sustains 6.9 tok/s at under 2 W with near-zero variance" — S66
- Phones throttle: the iPhone 16 Pro lost nearly half its throughput within two iterations, and the S24 Ultra hit an OS-enforced GPU frequency floor that terminated inference. [S66]
  > "the iPhone 16 Pro loses nearly half its throughput within two iterations" — S66
- Energy per token: 270.5 mJ on the NPU versus 297.3 mJ on the RTX 4050; phone power was not measurable. [S66]
- Cold-start latency is dominated by model loading: 11.86 s prefill on the NPU's first run. [S66]
- Artificial Analysis launched mobile benchmarking on 2026-08-24 (with Liquid AI). Latency is total wall-clock for a 1,024-token prompt plus 256-token response; time to first token is not reported. [S62, S63]
  > "Total wall-clock time to process a 1,024-token prompt and generate a 256-token response." — S63
- On an iPhone 17 Pro, LFM2.5-2.6B finished in 8.0 s using 2.3 GB; LFM2.5-230M took 0.9 s; Nanbeige4.2-3B took 21.4 s and 4.0 GB; Falcon-H1R-7B took 26.7 s; 9B models took over 25 s and 6.9 GB. Peak memory at 4K context ran from 0.4 GB to 6.9 GB, leaving "limited room for the operating system and other apps" on a 12 GB phone. [S62, S64]
  > "on an iPhone 17 Pro it answers a standard 1,024-token prompt in 8.0 seconds using 2.3 GB of memory" — S62
- Galaxy S26 Ultra figures (search summary only): LFM2.5-2.6B 2.45 GB and 18.6 s versus Nanbeige 3B 4.13 GB and 71.4 s. The tested devices (all 12 GB) are iPhone 18 Pro, iPhone 17 Pro, Galaxy S26 Ultra and Pixel 11 Pro. [S62, S63, S64]
- Quality score: a simple average of five evaluations (BFCL subset, IFBench, AA-Omniscience, GPQA Diamond, MATH-500) at 16K context; Nanbeige4.2-3B and LFM2.5-2.6B both score 63 (top average). Qwen3.5 9B (non-reasoning) scored 77% BFCL and 79% GPQA Diamond; LFM2.5-2.6B 59% IFBench. No cloud model appears in these results. [S62]
- Output speed: 55 tokens/s on an iPhone 17 Pro for an unnamed model; a teaser cites 120 tokens/s for Ternary Bonsai 2 on an iPhone 18 Pro Max (no test conditions). [S62, S65]
- Battery and heat depend on workload: performance "depends on thermals, power modes, cooling, and how each operating system accounts for memory"; a 64K-token generation could take over twenty minutes and substantial battery. [S62]
- Phi Silica's NPU energy figure (4.8 mWh for context processing on Snapdragon X Elite) comes from a 2024 blog (snippet only, possibly outdated). [S68]
- Ollama vs LM Studio speeds on Macs vary by blog: LM Studio's MLX backend 26-60% faster in one, and 17.1 vs 20.1 tok/s for qwen3.5:9b in another; not reliable benchmarks. [S44]

### Use cases, trade-offs and hybrid designs
- Privacy and offline use: Phi Silica processes prompts locally ("No user prompts or model outputs are transmitted to Microsoft or any third party during inference") for writing help, summarising, rewriting and local Q&A. Apple's framework gives access to the on-device model that works "without internet connectivity." [S67, S69]
  > "No user prompts or model outputs are transmitted to Microsoft or any third party during inference." — S67
- Cost: Apple describes Core AI as having zero token costs; Google says on-device execution "enables offline functionality, and reduces inference costs." [S57, S71]
- Hardware dependence: Phi Silica runs on Copilot+ NPUs, but on non-Copilot+ PCs it runs on the GPU with the same weights, with higher latency and power and possible laptop battery impact. [S67]
  > "GPU inference consumes more power; may significantly impact battery life on laptops." — S67
- Limitations: Microsoft warns the model "may generate plausible-sounding but factually incorrect responses," has a fixed context window that can drop earlier turns, is prompt-injection susceptible, and needs human oversight for high-stakes use. [S67]
- Gemini Nano documentation: removes network latency but "inference speed depends on device hardware"; token limits and capability boundaries apply. [S71]
- Hybrid routing: Android apps can "Automatically route requests to Gemini Flash or Gemini Pro models in the cloud when Gemini Nano is unavailable or unsupported on the user's device." [S71]
  > "Automatically route requests to Gemini Flash or Gemini Pro models in the cloud when Gemini Nano is unavailable or unsupported on the user's device." — S71
- Apple pairs a 4K on-device model with a 32K Private Cloud Compute model suggested for larger context and stronger reasoning; PCC use is subject to daily limits and free for App Store Small Business Program developers with under two million first-time downloads. [S69, S70, S16]
- An ICML 2026 paper reports that letting the on-device LLM decide when to call the cloud "significantly narrows the gap to full cloud LLMs" on reasoning benchmarks (author-reported; gap size not extracted). [S72]
  > "our method consistently outperforms baselines and significantly narrows the gap to full cloud LLMs" — S72

## Conflicts & open questions
- **GPTQ vs AWQ:** one study finds GPTQ with notable gains over AWQ on real-world tasks, particularly coding, and attributes earlier AWQ-over-GPTQ results to suboptimal hyperparameters [S31, S32] vs. another finding AWQ consistently outperforms GPTQ across tasks and model families [S19, S33]. Unresolved.
- **Qwen3 context length:** model cards give 32,768 tokens (native) [S1, S2, S3] vs. a secondary listing of 128K for the Qwen3 family [S18].
- **Qwen3-0.6B size:** the card overview says 0.6B (0.44B non-embedding) but the page header lists 0.8B [S1]; unresolved.
- **Gemma 4 edge sizes:** Google says about 2B and 4B effective [S12]; a search summary cited 2.3B and 4.5B (not adopted, no URL retained).
- **Apple on-device context:** Apple documents 4096 tokens [S15]; one unverified third-party post claimed 8,192 (not adopted).
- **Qwen3 4B 2507 on Artificial Analysis:** a score of 18 on the Intelligence Index [S6] vs. a snippet reporting -61 with 84% hallucination rate and 12.7% accuracy [S6]; the metrics are probably different, not reconciled.
- **Q4_K_M perplexity cost on Llama 3.1 8B:** about +0.18 over FP16 [S23] vs. "under 3%" [S24]; not reconciled.
- **Apple Core AI vs Core ML:** Apple directs LLM use to Core AI [S57]; some press describe Core AI as Core ML's successor and benchmark it against MLX [S47]; status not confirmed.
- **llama.cpp Hexagon backend status:** labelled experimental only in a sample log line [S40]; other sources say "in progress"; current status unconfirmed.
- **MLC LLM on Android:** README table lists OpenCL for Adreno and Mali [S41]; some secondary sources list Vulkan; may reflect an older pinned commit.
- **Ollama/LM Studio speed:** blogs give conflicting figures [S44]; engine routing by format unverified [S43].
- **Attribution of 14 tokens/s:** attributed to Nanbeige4.2-3B in one summary of the Artificial Analysis article [S62]; not resolved.
- **Gap:** No independent same-benchmark comparison of on-device SLMs against cloud models was found; no time-to-first-token figures for any phone; no verified phone energy per token or storage footprint.
- **Gap:** GGUF/k-quant accuracy at 1B-3B (only 8B fetched), 3B-specific GPTQ/AWQ drops, small-scale mixture-of-experts, and distillation accuracy cost versus teacher are uncovered.
- **Gap:** No primary RAM or memory-bandwidth tiers for phones and laptops; Apple Neural Engine, Intel, MediaTek and Samsung NPU details, MLC LLM/LM Studio current docs, and Mistral and other small families were not verified.
- **Gap:** Whether the named families are still the current leaders as of 2026-12-02 was not verified beyond launch dates; Llama 3.2 3B licence text and Apple on-device benchmarks were not retrieved.
- **Gap:** Several claims rest on search snippets only (flagged in the Sources table as "snippet only"); treat them as low confidence.

## Changelog
- 2026-12-02 (run 20261202-1313, standard): initial research, 72 sources.
