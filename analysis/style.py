"""One style for all figures: one font, one color per controller, thin grid, text in ink (never in the color of a series).

The colors were checked for the three common forms of color blindness and for contrast on white.
"""
import matplotlib
matplotlib.use('Agg')
import matplotlib._mathtext as _mt
import matplotlib.pyplot as plt
from matplotlib import font_manager

_mt.FontConstantsBase.sup1 = .42                             # lower superscript in ELM^Q
FONT = next((f for f in ('Arial', 'Liberation Sans', 'DejaVu Sans') if f in {x.name for x in font_manager.fontManager.ttflist}))

INK, INK2, GREY, AXIS, GRID = '#191919', '#5f6368', '#b4bac0', '#9aa0a6', '#e8eaed'
COLOR = {'RBS': '#d95f0e', 'ELMQ': '#1757ac', 'LP-pred': '#1a9e82', 'LP-pred*': '#8ccfc1', 'ELMQ-ahead': '#8fb3e0'}
NAME = {'RBS': 'RBS', 'ELMQ': r'ELM$^{\mathit{Q}}$', 'LP-pred': 'LP-pred', 'LP-pred*': 'LP-pred*',
        'ELMQ-ahead': r'ELM$^{\mathit{Q}}$-ahead'}
WIDTH = 6.457                                                # text width of the paper (inches)
STYLE = {
    'font.family': FONT, 'font.size': 7.5, 'text.color': INK,
    'mathtext.fontset': 'custom', 'mathtext.rm': FONT, 'mathtext.it': f'{FONT}:italic', 'mathtext.bf': f'{FONT}:bold',
    'axes.titlesize': 8, 'axes.labelsize': 7.5, 'axes.labelcolor': INK, 'axes.edgecolor': AXIS, 'axes.linewidth': .6,
    'axes.spines.top': False, 'axes.spines.right': False, 'axes.axisbelow': True,
    'xtick.labelsize': 7, 'ytick.labelsize': 7, 'xtick.color': AXIS, 'ytick.color': AXIS,
    'xtick.labelcolor': INK2, 'ytick.labelcolor': INK2, 'xtick.major.size': 2.5, 'ytick.major.size': 0,
    'xtick.major.width': .6, 'ytick.major.width': .6, 'xtick.major.pad': 2.5, 'ytick.major.pad': 3,
    'lines.linewidth': 1.5, 'lines.solid_capstyle': 'round', 'lines.solid_joinstyle': 'round',
    'legend.fontsize': 7, 'legend.frameon': False, 'pdf.fonttype': 42, 'savefig.dpi': 300,
}


def title(ax, letter, text, subtitle=None):
    """Panel title in bold, subtitle below it, both aligned on the left edge of the panel."""
    ax.annotate(f'({letter}) {text}', (0, 1), xycoords='axes fraction', xytext=(0, 4 if subtitle is None else 15),
                textcoords='offset points', ha='left', va='bottom', fontsize=8, fontweight='bold')
    if subtitle:
        ax.annotate(subtitle, (0, 1), xycoords='axes fraction', xytext=(0, 4), textcoords='offset points', ha='left',
                    va='bottom', fontsize=7, color=INK2)


def grid(ax, axis='y'):
    ax.grid(axis=axis, color=GRID, lw=.6, zorder=0)


def save(fig, folder, name):
    folder.mkdir(parents=True, exist_ok=True)
    fig.savefig(folder / f'{name}.pdf', metadata={'CreationDate': None})
    fig.savefig(folder / f'{name}.png', dpi=220)
    plt.close(fig)
    print('figure', name)
