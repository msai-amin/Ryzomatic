"""Position-shared classifier, trained exclusively on generated strips."""
from microprint import nn, torch, np, samples, TYPE, PROBE, fit

NAME = "shared_digits"


class Centers(nn.Module):
    def forward(self, x):
        return x[:, :, 0, [5,9,13,17,25,29,33]].transpose(1,2)


def model():
    return nn.Sequential(
        nn.Conv2d(1,32,3,padding=1),nn.BatchNorm2d(32),nn.ReLU(),
        nn.Conv2d(32,48,3,padding=1),nn.BatchNorm2d(48),nn.ReLU(),
        nn.Conv2d(48,64,3,stride=(2,1),padding=1),nn.BatchNorm2d(64),nn.ReLU(),
        nn.Conv2d(64,80,3,stride=(2,1),padding=1),nn.BatchNorm2d(80),nn.ReLU(),
        nn.Conv2d(80,96,(2,3),padding=(0,1)),nn.BatchNorm2d(96),nn.ReLU(),
        nn.Dropout(.1),nn.Conv2d(96,10,1),Centers())


if __name__=="__main__":
    torch.manual_seed(8157)
    torch.set_num_threads(3)
    images,truth = samples(100000,8157,TYPE)
    # Sparse ink dropout and speckle, without target-specific templates.
    images[np.random.default_rng(8157).random(images.shape,dtype=np.float32)<.008] ^= 255
    fit(model(),(images,truth),samples(2048,8158,PROBE),12,NAME)
