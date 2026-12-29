---
type: query
title: "Research: Additional GUI Evaluation Tools and Datasets"
created: 2026-12-24
origin: deep-research
tags: [research]
---

# Research: Additional GUI Evaluation Tools and Datasets

# Additional GUI Evaluation Tools and Datasets

As automated interface design and multimodal AI advance, specialized datasets and evaluation platforms have emerged to benchmark graphical user interface (GUI) understanding, automated design critique, and perceptual metrics. While general-purpose vision-language models often struggle with fine-grained UI details—such as tiny icons, typography, or localized layout patterns [9, 11]—targeted datasets and computational services bridge this gap.

---

## Datasets

### UICrit
* **Overview:** Introduced at UIST '24, **UICrit** is a dataset designed to enhance automated design evaluation and fine-tune large language models (LLMs) on natural language design critiques [1, 3]. It contains human-generated critiques, bounding box coordinates mapped to specific UI regions, and numerical quality ratings [1, 2].
* **Scale:** The public dataset (`uicrit_public.csv`) covers 1,000 mobile UI screens sourced from the RICO dataset, featuring 11,344 design critiques (evaluating each UI screen across three independent human annotators) [1, 2].
* **Key Attributes per Entry:**
  * `rico_id`: Identifier linking back to the source UI screenshot [2].
  * `task`: The primary functionality or purpose of the UI screen [2].
  * `usability_rating`: Score from 1 to 10 evaluating ease of use [1, 2].
  * `aesthetics_rating`: Score from 1 to 10 evaluating visual appeal [2].
  * `learnability` & `efficiency`: Granular sub-scores scaled from 1 to 5 [2].
  * `design_quality_rating`: Holistic score balancing usability and aesthetics [1, 2].
  * `comments`: Natural language feedback entries paired with normalized bounding box coordinates pointing to specific UI elements [1].
  * `comments_source`: Metadata indicating whether a critique originated from a human annotator (`human`), Gemini (`llm`), or both (`both`) [1].
* **License:** Creative Commons Attribution 4.0 International License (CC-BY 4.0) [1, 2].

---

## Evaluation Tools and Services

### Aalto Interface Metrics (AIM)
* **Overview:** **Aalto Interface Metrics (AIM)** is an open code repository and online web service (`interfacemetrics.aalto.fi`) dedicated to the computational evaluation of GUI designs [5, 6]. 
* **Core Functionality:** AIM pools and standardizes diverse, empirically validated models of user perception, visual search, and attention [5, 6]. Users input a web or UI design via URL or image, after which the system segments the layout and computes detailed metric breakdowns [5, 7].
* **Metrics Covered:** Spans 17 distinct evaluation dimensions—ranging from traditional design heuristics (such as symmetry) to complex predictive models of visual clutter, saliency, and visual learnability [5, 6, 7]. It outputs statistical comparisons and histograms benchmarking a design against standard patterns [5, 7].

---

## MLLM Benchmarks and Specialized Models

### Ferret-UI
* **Overview:** Developed by [[apple]] researchers (presented at ECCV and extended in *Ferret-UI 2* at ICLR), **Ferret-UI** is a specialized Multimodal Large Language Model (MLLM) optimized for grounded mobile UI comprehension [9].
* **Architectural Innovations:** Because UI screens feature elongated aspect ratios and dense clusters of small objects (e.g., status bar icons, text labels) compared to natural images, Ferret-UI incorporates an "any-resolution" adaptation [9, 10]. It divides portrait and landscape screens into sub-images to magnify local details before encoding [9, 10].
* **Capabilities & Tasks:** It supports open-ended instruction-following across three pillars:
  1. *Referring:* Locating UI widgets based on text descriptions.
  2. *Grounding:* Identifying coordinates for icons, text, and interactive regions.
  3. *Reasoning:* Executing functional inference, perception conversations, and multi-step task planning [9, 10].
* **Performance:** Ferret-UI outperforms standard open-source UI models and surpasses GPT-4V on elementary UI tasks [9, 10]. However, studies note limitations in capturing subjective global attributes (such as color harmony or overarching theme aesthetics) unless paired with explicit holistic design datasets like UICrit [11].

---

## Gaps and Future Directions
* **Subjective vs. Objective Metrics:** While tools like AIM excel at quantitative visual features (clutter, saliency, symmetry), capturing subjective human design intent and qualitative heuristic feedback requires rich language datasets like UICrit [1, 5].
* **Cross-Platform Generalization:** Most mobile datasets (RICO, UICrit, Ferret-UI) focus primarily on smartphone layouts, leaving open opportunities for expanded evaluation frameworks targeting desktop, tablet, and watch interfaces.

## References

1. [GitHub - google-research-datasets/uicrit: UICrit is a dataset containing human-generated natural language design critiques, corresponding bounding boxes for each critique, and design quality ratings for 1,000 mobile UIs from RICO. This dataset was collected for our UIST '24 paper: https://arxiv.org/abs/2407.08850. · GitHub](https://github.com/google-research-datasets/uicrit) — github.com
2. [https://raw.githubusercontent.com/google-research-datasets/uicrit/main/README.md](https://raw.githubusercontent.com/google-research-datasets/uicrit/main/README.md) — raw.githubusercontent.com
3. [UICrit: Enhancing Automated Design Evaluation with a UI Critique Dataset](https://dl.acm.org/doi/fullHtml/10.1145/3654777.3676381) — dl.acm.org
5. [Aalto Interface Metrics (AIM): A Service and Codebase for Computational GUI Evaluation](https://interfacemetrics.aalto.fi/static/publications/oulasvirta_et_al_2018.pdf) — interfacemetrics.aalto.fi
6. [Aalto Interface Metrics (AIM): A service and codebase for computational GUI evaluation - Aalto University's research portal](https://research.aalto.fi/en/publications/aalto-interface-metrics-aim-a-service-and-codebase-for-computatio) — research.aalto.fi
7. [Aalto Interface Metrics (AIM): A Service and Codebase for ...](https://www.kashyaptodi.com/data/AIM-UIST2018.pdf) — kashyaptodi.com
9. [Ferret-UI: Grounded Mobile UI Understanding with Multimodal LLMs - Apple Machine Learning Research](https://machinelearning.apple.com/research/ferretui-mobile) — machinelearning.apple.com
10. [A Summary of Apple's 'Ferret-U… - New Paradigm: AI Research Summaries - Apple Podcasts](https://podcasts.apple.com/us/podcast/a-summary-of-apples-ferret-ui-grounded-mobile/id1737607215?i=1000653896934) — podcasts.apple.com
11. [arXiv:2404.05719v1 [cs.CV] 8 Apr 2024](https://arxiv.org/pdf/2404.05719) — arxiv.org
