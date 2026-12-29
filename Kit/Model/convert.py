"""Makes the second-opinion model for activities.

Takes the image half of SigLIP 2 (google/siglip2-base-patch16-224, Apache 2.0), converts it to
Core ML and compresses it to 4 bits. The text half isn't shipped: each activity's wording is
turned into numbers here, once, and saved next to the model.

    pip install torch==2.7.0 "transformers==4.53.*" pillow sentencepiece coremltools==9.0
    python Model/convert.py
"""
import json
from pathlib import Path

import coremltools as ct
import coremltools.optimize.coreml as cto
import torch
from transformers import AutoModel, AutoProcessor

NAME = "google/siglip2-base-patch16-224"
OUT = Path(__file__).resolve().parent.parent / "Sources/PhotoReading/Resources"

# Keys must match the Activity list in PhotoReader.swift.
ACTIVITIES = {
    "hiking": "hiking on a trail", "walking": "walking", "running": "running", "swimming": "swimming",
    "cycling": "riding a bicycle", "camping": "camping with a tent", "boating": "rowing or riding in a boat",
    "fishing": "fishing", "skiing": "skiing", "sledding": "sledding", "climbing": "rock climbing",
    "sports": "playing a sport", "playing": "playing with toys", "gaming": "playing a video game",
    "cooking": "cooking or preparing food", "eating": "eating a meal", "drinking": "drinking from a cup or bottle",
    "performing": "performing music or on stage", "dancing": "dancing", "reading": "reading a book",
    "sleeping": "sleeping", "driving": "driving a car", "riding": "riding a horse",
    "shopping": "shopping in a store", "gardening": "gardening", "crafting": "making crafts",
    "working": "working at a desk",
}
# These give the model a way to say "no activity here".
NEUTRAL = [
    "a photo of a person posing for the camera", "a photo of a person standing", "a portrait of a person",
    "a photo of a person sitting", "a photo of a person using a phone", "a photo of an object",
    "a photo of a place with nobody in it", "a photo of an animal", "a photo of a document or sign",
]


class ImageHalf(torch.nn.Module):
    def __init__(self, model):
        super().__init__()
        self.vision = model.vision_model

    def forward(self, pixels):
        vector = self.vision(pixel_values=pixels).pooler_output
        return vector / vector.norm(dim=-1, keepdim=True)


model = AutoModel.from_pretrained(NAME, attn_implementation="eager").eval()
processor = AutoProcessor.from_pretrained(NAME)

traced = torch.jit.trace(ImageHalf(model).eval(), torch.zeros(1, 3, 224, 224), check_trace=False)
converted = ct.convert(
    traced,
    inputs=[ct.ImageType(name="image", shape=(1, 3, 224, 224), scale=1 / 127.5, bias=[-1, -1, -1])],
    outputs=[ct.TensorType(name="vector")],
    minimum_deployment_target=ct.target.macOS15,
    compute_precision=ct.precision.FLOAT16,
)
four_bit = cto.OpLinearQuantizerConfig(mode="linear_symmetric", dtype="int4", granularity="per_block", block_size=32)
small = cto.linear_quantize_weights(converted, cto.OptimizationConfig(four_bit))
small.license = "Apache 2.0. Derived from google/siglip2-base-patch16-224: image half only, converted to Core ML, 4-bit."
OUT.mkdir(parents=True, exist_ok=True)
small.save(str(OUT / "siglip2.mlpackage"))

prompts = [f"a photo of someone {words}" for words in ACTIVITIES.values()] + NEUTRAL
tokens = processor(text=[p.lower() for p in prompts], return_tensors="pt", padding="max_length", max_length=64, truncation=True)
with torch.inference_mode():
    vectors = torch.nn.functional.normalize(model.get_text_features(**tokens), dim=-1)
names = list(ACTIVITIES) + [None] * len(NEUTRAL)
(OUT / "activities.json").write_text(json.dumps({
    "scale": round(model.logit_scale.exp().item(), 4),
    "phrases": [{"activity": n, "vector": [round(x, 6) for x in v]} for n, v in zip(names, vectors.tolist())],
}))
