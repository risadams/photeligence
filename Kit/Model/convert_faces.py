"""Converts AuraFace's recogniser (glintr100.onnx, Apache 2.0, https://huggingface.co/fal/AuraFace-v1) to Core ML.

Usage: python convert_faces.py glintr100.onnx OUT.mlpackage [BITS]

Only this one file from that repository is used. The face finders bundled with it come from elsewhere,
under other terms, and the app uses Apple's Vision for that part.
Tested with torch 2.7.0 and coremltools 9.0.
"""
import sys

import coremltools as ct
import coremltools.optimize.coreml as cto
import numpy as np
import onnx
import torch
import torch.nn.functional as F
from onnx import numpy_helper


class FromOnnx(torch.nn.Module):
    """The network has only six kinds of layer, so it's simplest to run them straight from the file."""

    def __init__(self, path):
        super().__init__()
        graph = onnx.load(path).graph
        self.input, self.output = graph.input[0].name, graph.output[0].name
        self.nodes = [(n.op_type, list(n.input), n.output[0], {a.name: onnx.helper.get_attribute_value(a) for a in n.attribute}) for n in graph.node]
        self.names = {}
        for index, item in enumerate(graph.initializer):
            self.names[item.name] = f"w{index}"
            self.register_buffer(f"w{index}", torch.from_numpy(numpy_helper.to_array(item).copy()))

    def forward(self, image):
        made = {self.input: image}
        get = lambda name: made[name] if name in made else getattr(self, self.names[name])
        for kind, inputs, output, attributes in self.nodes:
            x = [get(name) for name in inputs]
            if kind == "Conv":
                pads = attributes["pads"]
                assert pads[:2] == pads[2:] and attributes["group"] == 1
                y = F.conv2d(x[0], x[1], x[2] if len(x) > 2 else None, attributes["strides"], pads[:2])
            elif kind == "BatchNormalization":
                y = F.batch_norm(x[0], x[3], x[4], x[1], x[2], training=False, eps=attributes["epsilon"])
            elif kind == "PRelu":
                y = F.prelu(x[0], x[1].flatten())
            elif kind == "Add":
                y = x[0] + x[1]
            elif kind == "Flatten":
                y = x[0].flatten(1)
            elif kind == "Gemm":
                y = F.linear(x[0], x[1], x[2])
            else:
                raise ValueError(kind)
            made[output] = y
        return made[self.output]


def main(source, out, bits=6):
    model = FromOnnx(source).eval()
    traced = torch.jit.trace(model, torch.zeros(1, 3, 112, 112))
    converted = ct.convert(
        traced,
        inputs=[ct.ImageType(name="face", shape=(1, 3, 112, 112), scale=1 / 127.5, bias=[-1, -1, -1], color_layout=ct.colorlayout.RGB)],
        outputs=[ct.TensorType(name="print", dtype=np.float32)],
        minimum_deployment_target=ct.target.iOS18,
        compute_precision=ct.precision.FLOAT16,
    )
    if bits < 16:
        config = cto.OptimizationConfig(global_config=cto.OpPalettizerConfig(nbits=bits, granularity="per_grouped_channel", group_size=16))
        converted = cto.palettize_weights(converted, config)
    converted.author = "fal (AuraFace v1), converted for Photeligence"
    converted.license = "Apache 2.0"
    converted.short_description = "Turns an aligned 112 by 112 face into 512 numbers that are close together for the same person."
    converted.save(out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 6)
