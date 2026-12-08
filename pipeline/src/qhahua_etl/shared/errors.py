"""Errores que el worker trata de forma especial."""


class PermanentError(Exception):
    """Un error que reintentar no arregla (un archivo que no es de Veritrade,
    un lote que ya no existe): el trabajo falla de inmediato, sin reintentos.

    El mensaje es para la persona que subió el archivo: en español y concreto.
    """
