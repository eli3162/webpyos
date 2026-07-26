import pyscript
class RAWHTML:
    def __init__(self, value):
        self.value = value

    def _repr_html_(self):
        return self.value

pyscript.display(RAWHTML('<p>HTML</p>'))